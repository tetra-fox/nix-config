# sonarr, radarr, prowlarr and qbittorrent in a wireguard netns, sabnzbd beside it, and the
# on-host helpers that configure them over their api
{inputs, ...}: let
  # VPN-Confinement caps namespace names at 7 chars (used as unit + iface suffix)
  netns = "wg";
in {
  fleet.caps.arr.description = "the site's arr stack and download clients";

  # the site's db and the media share, both real-site inputs the arrs can't run without
  fleet.isolation.arr-stack = {
    lab.topology.provides = ["db-server"];
    lab.storage.mounts.media.mountpoint = "/mnt/media";
  };

  flake.modules.nixos.arr-stack = {
    config,
    lib,
    pkgs,
    topo,
    ...
  }: let
    siteData = config.lab.site.dataDir;
    cfg = config.lab.arrStack;
    mediaGroup = config.lab.media.group;
    arrLib = import ./_lib.nix {inherit lib;};
    arrs = import ./_arrs.nix;
    # the stack's own files share the netns name, nothing outside reads it
    sub = path: lib.modules.importApply path {inherit netns;};
    vpn = config.vpnNamespaces.${netns};

    # a single server is the site's db while one exists, else the patroni cluster's vip
    dbHost = topo.endpointOf ["db-server" "db-ha-node"];
    dbRole = {
      name = "arr";
      passwordSecret = "postgres/roles/arr/password";
      owns = lib.concatMap (name: ["${name}-main" "${name}-log"]) (lib.attrNames arrs);
    };

    edgeCidrs = map (ip: "${ip}/32") (topo.provider "edge").ips;
    routeHost = sub: "${sub}.${config.lab.site.domain}";

    baseSettings = {
      auth = {
        method = "Forms";
        # caddy dials from a local address, so forward_auth stays the only login. direct
        # LAN access (api key readable via /initialize.json) is blocked by allowedIngress
        required = "DisabledForLocalAddresses";
      };
      # the local-address bypass is skipped while an untrusted X-Forwarded-For is present
      # (radarr 6+), so caddy's header has to be consumed for the bypass to see the client
      server.trustednetworks = lib.concatStringsSep "," edgeCidrs;
      log.level = "info";
      postgres = {
        host = dbHost;
        port = 5432;
        user = dbRole.name;
        password = {_sops = dbRole.passwordSecret;};
      };
    };

    mkServiceSettings = name: arr:
      lib.recursiveUpdate baseSettings {
        postgres = {
          main_db = "${name}-main";
          log_db = "${name}-log";
        };
        # caddy's hostname plus the netns address the on-host helpers dial. prowlarr's
        # app sync uses localhost, which the arrs always allow
        server.allowedhosts = "${routeHost name},${vpn.namespaceAddress}";
        # prowlarr's key isn't managed
        auth = lib.optionalAttrs (arr.library != null) {apikey = {_sops = "${name}/api_key";};};
      };

    allSopsRefs = lib.unique (lib.concatLists (
      lib.mapAttrsToList (name: arr: arrLib.collectSopsRefs (mkServiceSettings name arr)) arrs
    ));

    mkEnvFileContent = name: arr: let
      prefix = lib.toUpper name;
      envVars = arrLib.mkServarrEnv (s: config.sops.placeholder.${s}) prefix (mkServiceSettings name arr);
    in
      lib.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "${k}=${v}") envVars);

    # vpnConfinement already binds to the wg unit, `requires` is a redundant fail-closed guard
    netnsDeps = {
      requires = ["${netns}.service"];
      vpnConfinement = {
        enable = true;
        vpnNamespace = netns;
      };
      # servarr modules hardcode UMask 0022, which makes library dirs unwritable to the
      # rest of the media group (UnauthorizedAccessException on import)
      serviceConfig = {UMask = lib.mkForce "0002";} // arrHardening;
    };

    # mkDefault so upstream module settings win. no MemoryDenyWriteExecute: the .NET JIT
    arrHardening = lib.mapAttrs (_: lib.mkDefault) {
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "full";
      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectProc = "invisible";
      RestrictSUIDSGID = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      LockPersonality = true;
      CapabilityBoundingSet = "";
      SystemCallArchitectures = "native";
    };

    # the arrs don't retry a failed initial db connection, they park alive ("Non-recoverable
    # failure") so Restart never fires. pg_isready does a real handshake, so haproxy accepting
    # tcp with no healthy backend still reads as not ready
    waitForDb = pkgs.writeShellScript "arr-wait-for-postgres" ''
      until ${lib.getExe' pkgs.postgresql "pg_isready"} -q -h ${dbHost} -p 5432 -t 3; do
        sleep 2
      done
    '';

    dbGate.serviceConfig = {
      ExecStartPre = lib.mkBefore ["${waitForDb}"];
      TimeoutStartSec = 180;
    };
  in {
    imports = [
      inputs.vpn-confinement.nixosModules.default
      (sub ./_vpn.nix)
      (sub ./_qbittorrent.nix)
      (sub ./_sabnzbd.nix)
      (lib.modules.importApply ./_reseek.nix {inherit inputs netns;})
      (sub ./_recyclarr.nix)
      (sub ./_downloadclients.nix)
      (sub ./_jellyfin-notify.nix)
      (sub ./_cleanup-profiles.nix)
    ];

    options.lab.arrStack = {
      # the store keeps library/, torrents/ and nzb/ in one dataset so the arrs can hardlink
      torrentsPath = lib.mkOption {
        type = lib.types.str;
        default = "${config.lab.storage.mounts.media.mountpoint}/torrents";
        defaultText = lib.literalExpression ''"''${config.lab.storage.mounts.media.mountpoint}/torrents"'';
        description = "qbittorrent's download dir. baked into the arr dbs, so moving it marks every item missing";
      };
      nzbPath = lib.mkOption {
        type = lib.types.str;
        default = "${config.lab.storage.mounts.media.mountpoint}/nzb";
        defaultText = lib.literalExpression ''"''${config.lab.storage.mounts.media.mountpoint}/nzb"'';
        description = "sabnzbd's download dir. baked into the arr dbs, so moving it marks every item missing";
      };

      wgMtu = lib.mkOption {
        type = lib.types.int;
        default = 1320; # AirVPN
        description = "MTU of the wg interface, written as the MTU line of wg.conf";
      };

      lanProxyPorts = lib.mkOption {
        type = lib.types.attrsOf lib.types.port;
        default = {
          sonarr = 8989;
          radarr = 7878;
          prowlarr = 9696;
          qbittorrent = 8888; # off 8080, which sabnzbd takes
        };
        description = "host ports DNAT'd into the netns, one per netns web ui";
      };

      torrentingPort = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = ''
          qbittorrent's listen port, assigned per account by the VPN provider

          null leaves qbittorrent its own pick, which nothing forwards, so no peer can connect in.
        '';
      };

      sabnzbdHostWhitelist = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = ''
          extra hostnames for sabnzbd's host_whitelist

          the hostname caddy proxies it under must be listed or requests fail with
          "Hostname verification failed".
        '';
      };
    };

    config = lib.mkMerge [
      {
        assertions = [
          {
            assertion = dbHost != null;
            message = "arr-stack: the arrs keep their state in postgres, and no host in site '${topo.mySite}' provides db-server or db-ha-node";
          }
          # declaring gatedServices here would create the entry and hide a missing mountpoint
          {
            assertion = config.lab.storage.mounts ? media;
            message = "arr-stack: the arrs download into the media share, and ${config.networking.hostName} mounts none (lab.storage.mounts.media)";
          }
        ];

        lab = {
          topology = {
            provides = ["arr"];

            # netns arrs are DNAT'd (forward chain), scoped by allowedIngress instead of the
            # input firewall. sabnzbd is outside the netns
            routes = let
              # behind authentik wherever the site runs it, lan_only alone otherwise
              mw = ["lan_only"] ++ lib.optional ((topo.provider "auth-server").hosts != []) "forward_auth";
              arrRoute = openFirewall: title: sub: port: {
                host = routeHost sub;
                inherit title port openFirewall;
                appGroup = "stealing";
                middlewares = mw;
              };
              netnsRoute = arrRoute false;
            in [
              (netnsRoute "qBittorrent" "qb" cfg.lanProxyPorts.qbittorrent)
              (netnsRoute "Sonarr" "sonarr" cfg.lanProxyPorts.sonarr)
              (netnsRoute "Radarr" "radarr" cfg.lanProxyPorts.radarr)
              (netnsRoute "Prowlarr" "prowlarr" cfg.lanProxyPorts.prowlarr)
              (arrRoute true "SABnzbd" "sabnzbd" config.services.sabnzbd.settings.misc.port)
            ];

            # the site's db host creates the role
            publish.db-client.roles.${dbRole.name} = {
              inherit (dbRole) passwordSecret owns;
              clauses = {};
            };
          };

          # the db allow-lists this host's address, which the netns traffic is SNAT'd to
          postgres.client.enable = true;

          # the arrs log more to <name>.txt than stdout. sabnzbd and qbittorrent logs are
          # 0600 and stay journal-only
          logging = {
            extraGroups = [mediaGroup];
            fileSources =
              map (name: {
                job = name;
                path = "${siteData}/${name}/logs/${name}.txt";
              })
              (lib.attrNames arrs);
          };
        };

        # the arrs reach the db outside the tunnel, masqueraded to this host's address
        vpnNamespaces.${netns}.allowedEgress = [dbHost];
      }

      {
        sops.secrets = lib.genAttrs allSopsRefs (_: {});

        sops.templates =
          lib.mapAttrs' (name: arr:
            lib.nameValuePair "${name}.env" {
              content = mkEnvFileContent name arr;
              restartUnits = ["${name}.service"];
              # default root 0400 on purpose: systemd reads EnvironmentFile as root, and a
              # media-group mode would leak the pg password to every media member
            })
          arrs;
      }

      {
        services = lib.mkMerge (lib.mapAttrsToList (name: arr:
            lib.optionalAttrs (arr.library != null) {
              ${name} = {
                enable = true;
                group = mediaGroup;
                dataDir = "${siteData}/${name}";
                environmentFiles = [config.sops.templates."${name}.env".path];
                # mirror the env-injected values so the module defaults don't override them
                settings = {
                  auth.method = "Forms";
                  auth.required = "DisabledForLocalAddresses";
                  log.level = "info";
                };
              };
            })
          arrs);
      }

      {
        users.groups.${mediaGroup}.gid = config.lab.media.gid;
        users.users =
          lib.mapAttrs (name: arr:
            if arr.library != null
            then {inherit (arr) uid;}
            else {
              isSystemUser = true;
              inherit (arr) uid;
              group = mediaGroup;
              home = "${siteData}/${name}";
            })
          arrs;

        # upstream only sets StateDirectory for the default dataDir, without it the unit
        # fails "Cannot create AppFolder"
        systemd.tmpfiles.rules =
          map (name: "d ${siteData}/${name} 0750 ${name} ${mediaGroup} -") (lib.attrNames arrs);
      }

      {
        systemd.services = lib.mkMerge [
          (lib.mapAttrs (name: arr:
              if arr.library != null
              then netnsDeps
              else
                # recursiveUpdate, // would drop netnsDeps' serviceConfig
                lib.recursiveUpdate netnsDeps {
                  description = lib.toSentenceCase name;
                  wantedBy = ["multi-user.target"];
                  serviceConfig = {
                    Type = "simple";
                    User = name;
                    Group = mediaGroup;
                    ExecStart = "${pkgs.${name}}/bin/${lib.toSentenceCase name} -nobrowser -data=${siteData}/${name}";
                    EnvironmentFile = [config.sops.templates."${name}.env".path];
                    Restart = "on-failure";
                  };
                })
            arrs)

          {qbittorrent = netnsDeps;}

          (lib.mapAttrs (_: _: dbGate) arrs)
        ];
      }
    ];
  };
}
