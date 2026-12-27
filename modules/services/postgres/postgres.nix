# server.enable runs services.postgresql here, ha.enable joins a patroni cluster behind a keepalived
# vip. both share roles, pg_hba, the dump and the backup dir, so clients don't notice a mode change
{fleet, ...}: {
  fleet.caps = {
    db-server.description = "a single postgres server, the site's db while one exists";
    db-client.description = "a host whose services connect to the site's db, so the db allows its address";
    db-ha-node.description = "a member of the site's patroni postgres cluster";
  };

  flake.modules.nixos.postgres = {
    config,
    lib,
    pkgs,
    topo,
    ...
  }: let
    siteData = config.lab.site.dataDir;
    cfg = config.lab.postgres;
    inherit (cfg) ha backup;

    serving = cfg.server.enable || ha.enable;

    clients = topo.provider "db-client";

    clientCidrs = lib.unique (map (ip: "${ip}/32") clients.ips ++ cfg.extraAllowedCidrs);

    # idempotent, so it runs after ensureUsers and on every reconcile
    roleSql = import ./_role-sql.nix {inherit lib;};

    # the unit that applies a role's password: its own oneshot, or the cluster's reconcile
    roleUnit = name:
      if ha.enable
      then "patroni-role-reconcile.service"
      else "postgresql-set-${name}-password.service";

    # a single server's addresses and their NICs. fleet clients use the east-west one, admin
    # psql the server-VLAN one
    serverAddrs = lib.filter (a: a.addr != null) [
      {
        addr = config.lab.site.internalIp;
        iface = config.lab.site.internalInterface;
      }
      {
        addr = config.lab.site.hostIp;
        iface = config.lab.site.serverInterface;
      }
    ];

    # where clients reach postgres: the vip's interface, or every address a single server listens on
    servedInterfaces =
      if ha.enable
      then [config.lab.site.internalInterface]
      else map (a: a.iface) serverAddrs;

    onStoreMount = dir:
      lib.any (m: dir == m.mountpoint || lib.hasPrefix "${m.mountpoint}/" dir)
      (lib.attrValues config.lab.storage.mounts);

    # the patroni-owned socket the reconcile and the dump connect through. a server that's
    # down or still starting answers nothing, which reads as not the leader
    leaderQuery = ''"$(${cfg.package}/bin/psql -tAqc 'SELECT NOT pg_is_in_recovery()' -h /run/postgresql -U postgres -d postgres 2>/dev/null)"'';

    dumpUser =
      if ha.enable
      then "patroni"
      else "postgres";

    mkRoleUnit = name: role: {
      description = "set ${name} postgres role password + ownership from sops";
      after = ["postgresql-setup.service"];
      requires = ["postgresql-setup.service"];
      wantedBy = ["postgresql.service"];
      serviceConfig = {
        Type = "oneshot";
        User = "postgres";
        RemainAfterExit = true;
        LoadCredential = "pgpass:${config.sops.secrets.${role.passwordSecret}.path}";
      };
      # quoted heredoc so the SQL reaches psql literally (db names may contain hyphens)
      script = ''
        PGROLEPASS="$(cat "$CREDENTIALS_DIRECTORY/pgpass")" ${cfg.package}/bin/psql <<'EOF'
        \getenv pass PGROLEPASS
        ${roleSql {
          inherit name role;
          passwordVar = "pass";
        }}
        EOF
      '';
    };

    selfIp = config.lab.site.internalIp;
    internalCidr = config.lab.site.internalCidr;

    # etcd, haproxy and replication address peers on the internal VLAN, never ipOf's hostIp fallback
    haMembers = (topo.provider "db-ha-node").each;
    haNodes =
      map (member: {
        inherit (member) host;
        ip = member.internalIp;
      })
      haMembers;
    haNodesWithoutInternalIp = map (node: node.host) (lib.filter (node: node.ip == null) haNodes);
    haNodeIps = map (node: node.ip) haNodes;
    otherNodeIps = lib.filter (ip: ip != selfIp) haNodeIps;

    patroniRestPort = 8008;

    # neither a psql variable nor an env var can hold a hyphen
    varName = lib.replaceStrings ["-"] ["_"];
    pwVar = name: "pw_${varName name}";
    pwEnv = name: "PGPASS_${lib.toUpper (varName name)}";

    roleReconcileSql =
      lib.concatStringsSep "\n"
      (lib.mapAttrsToList (name: role:
          ''
            \getenv ${pwVar name} ${pwEnv name}
          ''
          + roleSql {
            inherit name role;
            passwordVar = pwVar name;
          })
        cfg.roles);

    # read back by \getenv. not psql -v, argv is world-readable in /proc/<pid>/cmdline
    roleCredEnv =
      lib.concatStringsSep " " (lib.mapAttrsToList (name: _: ''${pwEnv name}="$(cat "$CREDENTIALS_DIRECTORY/${name}")"'')
        cfg.roles);

    roleLoadCreds =
      lib.mapAttrsToList (name: role: "${name}:${config.sops.secrets.${role.passwordSecret}.path}")
      cfg.roles;

    pgHba =
      [
        "local all all trust"
        "host replication replicator ${internalCidr} scram-sha-256"
      ]
      ++ map (cidr: "host all all ${cidr} scram-sha-256") (lib.unique (clientCidrs ++ [internalCidr]));

    haproxyBackends =
      lib.concatMapStringsSep "\n"
      (node: "    server ${node.host} ${node.ip}:5432 check port ${toString patroniRestPort}")
      haNodes;

    haproxyConfig = ''
      global
          maxconn 200
      defaults
          mode tcp
          timeout connect 5s
          # authentik and other pooled clients hold long lived connections.
          # long timeout so their sessions don't die
          option tcpka
          timeout client 24h
          timeout server 24h
      listen postgres-write
          bind ${ha.vip}:5432
          option httpchk GET /primary
          http-check expect status 200
          default-server inter 3s fall 3 rise 2 on-marked-down shutdown-sessions
      ${haproxyBackends}
    '';

    selfIndex = lib.lists.findFirstIndex (ip: ip == selfIp) 0 haNodeIps;
  in {
    options.lab.postgres = {
      server.enable = lib.mkEnableOption "a single postgres server on this host";

      ha = {
        enable = lib.mkEnableOption "this host as one member of the site's patroni cluster (instead of server.enable)";

        vip = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            the floating virtual IP HAProxy binds and clients reach, on the internal VLAN

            every member declares the same value. it is published as the vip fact of db-ha-node,
            so clients find the current primary without naming a node.
          '';
        };

        scope = lib.mkOption {
          type = lib.types.str;
          default = "${topo.mySite}-pg";
          defaultText = lib.literalMD "`<site>-pg`, from the host's site";
          description = "patroni scope, the cluster name every member shares. also names the etcd cluster token <scope>-etcd";
        };

        virtualRouterId = lib.mkOption {
          type = lib.types.int;
          default = 51;
          description = "VRRP router id for the db VIP, unique per L2 segment (see lab.vrrp.virtualRouterId)";
        };

        bootstrapHold = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "install the HA stack but leave etcd/patroni/haproxy/keepalived stopped (for a coordinated cluster bootstrap)";
        };
      };

      openFirewall =
        lib.mkEnableOption "5432/tcp on the interfaces clients reach postgres on"
        // {default = true;};

      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.postgresql_17;
      };

      extraAllowedCidrs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "additional pg_hba CIDRs beyond the site's db clients (admin VLAN, external tools)";
      };

      passwordUnits = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        readOnly = true;
        description = "role -> the unit that sets its password, for consumers that order after it";
      };

      # a dropped db is dropped on every standby too, so the cluster still needs a dump
      backup = {
        enable = lib.mkEnableOption "a nightly pg_dumpall of every database + globals into backup.dir";

        dir = lib.mkOption {
          type = lib.types.str;
          default = "${config.lab.site.dataDir}/postgres-dumps";
          defaultText = lib.literalExpression ''"''${config.lab.site.dataDir}/postgres-dumps"'';
          description = "where dumps land. the module creates it unless it sits on a store mount, which the store host creates";
        };

        keep = lib.mkOption {
          type = lib.types.ints.positive;
          default = 14;
          description = "dump generations to keep in dir, older ones are pruned after each run";
        };

        onCalendar = lib.mkOption {
          type = lib.types.str;
          default = "14:00";
          description = "systemd OnCalendar expression for the dump, in UTC. the default lands before the store box's 14:30 restic run, see SCHEDULE.md";
        };
      };

      admin = {
        enable = lib.mkEnableOption "an `admin` superuser role for dbeaver/psql access";
        passwordSecret = lib.mkOption {
          type = lib.types.str;
          default = "postgres/admin/password";
          description = "name of the sops secret holding the admin role's password";
        };
      };
    };

    config = lib.mkMerge [
      {
        lab.postgres.passwordUnits = lib.mapAttrs (name: _: roleUnit name) cfg.roles;

        # a role, so both the single-server unit and the HA reconcile create it
        lab.postgres.roles = lib.mkIf cfg.admin.enable {
          admin = {
            inherit (cfg.admin) passwordSecret;
            clauses = {
              superuser = true;
              createdb = true;
              createrole = true;
              replication = true;
            };
          };
        };
      }

      (lib.mkIf serving {
        # a client publishes the roles it connects as. a host defining the same role differently
        # fails the merge instead of silently replacing the published one
        lab.postgres.roles = lib.mkMerge (map (client: client.facts.roles or {}) clients.each);

        assertions = [
          {
            assertion = !(cfg.server.enable && ha.enable);
            message = "lab.postgres.ha.enable and lab.postgres.server.enable are mutually exclusive, patroni runs postgres itself";
          }
        ];

        sops.secrets =
          lib.mapAttrs' (name: role: lib.nameValuePair role.passwordSecret {restartUnits = [(roleUnit name)];})
          cfg.roles;

        # 5432 has scram + pg_hba. a cluster serves on the vip, which sits on the internal VLAN
        networking.firewall.interfaces = lib.mkIf cfg.openFirewall (lib.genAttrs servedInterfaces (_: {
          allowedTCPPorts = [5432];
        }));
      })

      (lib.mkIf cfg.server.enable {
        lab.topology.provides = ["db-server"];

        # nix-topology prints 0.0.0.0 whenever enableTCPIP is set, it never reads listen_addresses
        topology.self.services.postgresql.details.listen.text =
          lib.mkForce "${config.services.postgresql.settings.listen_addresses}:${toString config.services.postgresql.settings.port}";

        services.postgresql = {
          enable = true;
          inherit (cfg) package;
          dataDir = "${siteData}/postgresql/${cfg.package.psqlSchema}";
          enableTCPIP = true;
          # enableTCPIP hard-sets the wildcard
          settings.listen_addresses = lib.mkForce (lib.concatStringsSep ", " (lib.unique (["127.0.0.1"] ++ map (a: a.addr) serverAddrs)));
          authentication =
            lib.optionalString (clientCidrs != [])
            (lib.concatMapStringsSep "\n" (cidr: "host all all ${cidr} scram-sha-256") clientCidrs + "\n");

          ensureUsers =
            lib.mapAttrsToList (name: role: {
              inherit name;
              ensureClauses = role.clauses;
            })
            cfg.roles;

          ensureDatabases = lib.unique (lib.concatMap (r: r.owns) (lib.attrValues cfg.roles));
        };

        # the unit bind-mounts dataDir, missing it fails with 226/NAMESPACE
        systemd.tmpfiles.rules = [
          "d ${siteData}/postgresql 0700 postgres postgres -"
          "d ${config.services.postgresql.dataDir} 0700 postgres postgres -"
        ];

        systemd.services =
          lib.mapAttrs' (
            name: role:
              lib.nameValuePair "postgresql-set-${name}-password" (mkRoleUnit name role)
          )
          cfg.roles;
      })

      (lib.mkIf ha.enable {
        lab.topology = {
          provides = ["db-ha-node"];
          publish.db-ha-node = {inherit (ha) vip;};
        };

        assertions = [
          {
            assertion = ha.vip != null;
            message = "lab.postgres.ha.enable requires lab.postgres.ha.vip (the floating endpoint clients reach)";
          }
          {
            assertion = haNodesWithoutInternalIp == [];
            message = "lab.postgres.ha: every db-ha-node needs lab.site.internalIp (etcd and haproxy address peers on the internal VLAN), missing on: ${lib.concatStringsSep ", " haNodesWithoutInternalIp}";
          }
          {
            assertion = internalCidr != null;
            message = "lab.postgres.ha.enable requires lab.site.internalCidr (pg_hba scopes replication and client auth to the internal VLAN's subnet)";
          }
        ];

        # initialClusterState = "new" is only read on an empty data dir, so a wiped node can't
        # rejoin on its own. runbook in README-ha.md
        services = {
          etcd = {
            enable = true;
            name = config.networking.hostName;
            dataDir = "${siteData}/etcd";
            initialCluster = map (node: "${node.host}=http://${node.ip}:2380") haNodes;
            initialClusterState = "new";
            initialClusterToken = "${ha.scope}-etcd";
            listenPeerUrls = ["http://${selfIp}:2380"];
            initialAdvertisePeerUrls = ["http://${selfIp}:2380"];
            listenClientUrls = ["http://${selfIp}:2379" "http://127.0.0.1:2379"];
            advertiseClientUrls = ["http://${selfIp}:2379"];
            # patroni rewrites its lease keys every loop, uncompacted revisions hit the 2G quota
            # and etcd goes read-only. compaction doesn't shrink the file, see README-ha.md
            extraConf = {
              AUTO_COMPACTION_MODE = "periodic";
              AUTO_COMPACTION_RETENTION = "1h";
            };
          };

          patroni = {
            enable = true;
            inherit (ha) scope;
            name = config.networking.hostName;
            nodeIp = selfIp;
            otherNodesIps = otherNodeIps;
            postgresqlPackage = cfg.package;
            # overriding postgresqlDataDir drops the module's StateDirectory, tmpfiles creates it
            dataDir = "${siteData}/patroni";
            postgresqlDataDir = "${siteData}/patroni/pgdata/${cfg.package.psqlSchema}";
            restApiPort = patroniRestPort;
            softwareWatchdog = true;

            environmentFiles = {
              PATRONI_SUPERUSER_PASSWORD = config.sops.secrets."postgres/superuser/password".path;
              PATRONI_REPLICATION_PASSWORD = config.sops.secrets."postgres/replication/password".path;
            };

            settings = {
              etcd3.hosts = map (ip: "${ip}:2379") haNodeIps;

              bootstrap = {
                dcs = {
                  ttl = 30;
                  loop_wait = 10;
                  retry_timeout = 10;
                  maximum_lag_on_failover = 1048576;
                  # a member's slot is dropped this long after it leaves, and with it the WAL the
                  # member needs to catch up. past that it needs a reinit, see README-ha.md
                  member_slots_ttl = "1d";
                  postgresql = {
                    use_pg_rewind = true;
                    parameters = {
                      max_connections = 200;
                      # bounds what a slot for an absent member can hold on the 12G disks
                      max_slot_wal_keep_size = "2GB";
                    };
                    pg_hba = pgHba;
                  };
                };
                initdb = [
                  "encoding=UTF-8"
                  "data-checksums"
                ];
              };

              postgresql = {
                authentication = {
                  replication.username = "replicator";
                  superuser.username = "postgres";
                };
                # fixed path for the reconcile and dump units
                parameters.unix_socket_directories = "/run/postgresql";
              };
            };
          };

          haproxy = {
            enable = true;
            config = haproxyConfig;
          };
        };

        systemd = {
          # patroni owns the one watchdog device
          settings.Manager.RuntimeWatchdogSec = lib.mkForce "0";

          services = lib.mkMerge [
            {
              # /dev/watchdog exists before the module's udev rule loads, so it never applies and
              # patroni can't become primary. chown too in case the retrigger races
              patroni-watchdog-perms = {
                description = "give the patroni user /dev/watchdog (chown + re-apply the udev rule) before patroni";
                before = ["patroni.service"];
                wantedBy = ["multi-user.target"];
                requiredBy = ["patroni.service"];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  ExecStart = [
                    "${pkgs.systemd}/bin/udevadm trigger --subsystem-match=misc --action=add"
                    "${pkgs.systemd}/bin/udevadm settle"
                    "${pkgs.coreutils}/bin/chown patroni:patroni /dev/watchdog"
                  ];
                };
              };

              patroni-role-reconcile = {
                description = "reconcile postgres roles/passwords/ownership on the patroni leader";
                after = ["patroni.service"];
                wantedBy = ["multi-user.target"];
                serviceConfig = {
                  Type = "oneshot";
                  # no postgres OS user here, the local trust line lets patroni in as the postgres role
                  User = "patroni";
                  RemainAfterExit = true;
                  LoadCredential = roleLoadCreds;
                };
                script = ''
                  # not /primary: the leader lock can be held while promotion is still read-only,
                  # which fails ALTER ROLE. replicas never leave recovery and fall through
                  for i in $(seq 1 30); do
                    if [ ${leaderQuery} = t ]; then
                      ${roleCredEnv} ${cfg.package}/bin/psql -v ON_ERROR_STOP=1 -h /run/postgresql -U postgres -d postgres <<'EOF'
                  ${roleReconcileSql}
                  EOF
                      exit 0
                    fi
                    sleep 2
                  done
                  echo "not a read-write leader after 60s, reconcile is the leader's job, exiting 0"
                  exit 0
                '';
              };
            }

            # installed but nothing auto-starts, so no node bootstraps a partial cluster. clear the
            # hold on all members and deploy together
            (lib.mkIf ha.bootstrapHold {
              etcd.wantedBy = lib.mkForce [];
              patroni.wantedBy = lib.mkForce [];
              haproxy.wantedBy = lib.mkForce [];
              patroni-role-reconcile.wantedBy = lib.mkForce [];
            })
          ];

          # nixpkgs starts keepalived from this timer, not a wantedBy, so the hold goes here
          timers.keepalived-boot-delay = lib.mkIf ha.bootstrapHold {
            wantedBy = lib.mkForce [];
          };

          tmpfiles.rules = [
            "d ${siteData}/etcd 0700 etcd etcd -"
            # patroni creates the versioned leaf itself
            "d ${siteData}/patroni 0750 patroni patroni -"
            "d ${siteData}/patroni/pgdata 0750 patroni patroni -"
            "d /run/postgresql 0755 patroni patroni -"
          ];
        };

        # haproxy binds the VIP on nodes that don't hold it, so it's ready on failover
        boot.kernel.sysctl."net.ipv4.ip_nonlocal_bind" = 1;

        lab.vrrp = {
          enable = true;
          inherit (ha) vip;
          vrrpInterface = config.lab.site.internalInterface;
          vipInterface = config.lab.site.internalInterface;
          inherit (ha) virtualRouterId;
          priorityIndex = selfIndex;
          unicastSrcIp = selfIp;
          unicastPeers = otherNodeIps;
          instanceName = "pgvip";
          healthCheck = {
            name = "chk_haproxy";
            # haproxy down moves the VIP to a node that can route to the db
            script = "${pkgs.procps}/bin/pgrep -x haproxy";
          };
        };

        # patroni reads these directly and only sets them at bootstrap. a new value needs ALTER ROLE
        # on the leader, then a member-by-member restart
        sops.secrets = {
          "postgres/superuser/password" = lib.mkDefault {owner = "patroni";};
          "postgres/replication/password" = lib.mkDefault {owner = "patroni";};
        };

        # etcd and the patroni REST api have no auth or TLS, and the internal VLAN carries the site's
        # other hosts too, so only cluster members get in
        networking.firewall.extraInputRules = fleet.allow-from haNodeIps [2379 2380 patroniRestPort];

        # the VRRP accept rule comes from the fleet contract (lab.vrrp)
      })

      (lib.mkIf (serving && backup.enable) {
        systemd = {
          services.postgres-dump = {
            description = "pg_dumpall ${lib.optionalString ha.enable "from the patroni leader "}to ${backup.dir} (keep newest ${toString backup.keep})";
            after = [
              (
                if ha.enable
                then "patroni.service"
                else "postgresql.service"
              )
            ];
            # a member whose patroni is down isn't the leader, the dump skips instead of starting it
            requires = lib.mkIf cfg.server.enable ["postgresql.service"];
            unitConfig.RequiresMountsFor = [backup.dir];
            serviceConfig = {
              Type = "oneshot";
              User = dumpUser;
              # a wedged nfs write fails the unit instead of hanging
              TimeoutStartSec = "15min";
            };
            # every member runs the timer, only the leader dumps. a failover racing the timer can
            # skip one night, the next run self-heals
            script =
              lib.optionalString ha.enable ''
                if [ ${leaderQuery} != t ]; then
                  echo "not the leader, the dump is the leader's job"
                  exit 0
                fi
              ''
              + ''
                set -o pipefail
                # a crashed run leaves a .partial, never let it sit where restic ships it
                rm -f ${backup.dir}/*.sql.zst.partial
                out="${backup.dir}/all-$(date -u +%Y%m%dT%H%M%SZ).sql.zst"
                ${cfg.package}/bin/pg_dumpall -h /run/postgresql -U postgres | ${pkgs.zstd}/bin/zstd -q -o "$out.partial"
                mv "$out.partial" "$out"
                # lexical sort is chronological with this timestamp format
                ls -1 ${backup.dir}/all-*.sql.zst | head -n -${toString backup.keep} | xargs -r rm --
              '';
          };

          timers.postgres-dump = {
            wantedBy = lib.optionals (!ha.bootstrapHold) ["timers.target"];
            timerConfig = {
              OnCalendar = backup.onCalendar;
              Persistent = true;
            };
          };

          # a dir on a store mount is made by the store host, a chown through an all_squash export fails
          tmpfiles.rules = lib.mkIf (!onStoreMount backup.dir) ["d ${backup.dir} 0700 ${dumpUser} ${dumpUser} -"];
        };
      })
    ];
  };
}
