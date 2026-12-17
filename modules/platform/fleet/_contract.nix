# the contract: every option two or more features exchange, declared once on every nixos host
# so no feature imports another just to reach an option. the rule it holds features to:
# - imports: input modules only, never another feature
# - reads: its own options, upstream options, this contract and topo, never another feature's lab.*
# - writes: its own options, upstream options and contributions here, never another feature's lab.*
# an option only one feature touches stays in that feature, or this becomes a second monolith.
# isolation-<name> evaluates each feature on a host with only this contract, so a break shows
{caps}: {
  config,
  lib,
  topo,
  ...
}: let
  inherit (config.lab) topology;
  inherit (config.lab) net;

  # 10.<site>.<vlan>, the first three octets of a vlan's /24. null on a host that belongs to no site
  prefixOf = vlan:
    if net.siteId == null
    then null
    else "10.${toString net.siteId}.${toString vlan}";

  inPrefix = prefix: octet:
    if prefix == null || octet == null
    then null
    else "${prefix}.${toString octet}";
in {
  config = {
    lab.topology.provides = lib.optional config.lab.postgres.client.enable "db-client";

    # sshd, sops, disko and lanzaboote place their state by these. off here so hosts without
    # the impermanence feature (workstations, wsl) bind nothing. the input module's own
    # defaults would name the volume "main"
    environment.persistence.main = {
      enable = lib.mkDefault false;
      persistentStoragePath = "/persist";
    };

    # facts nobody can find are a typo or a missing provides line
    assertions =
      lib.mapAttrsToList (cap: _: {
        assertion = lib.elem cap topology.provides;
        message = "lab.topology.publish.${cap} is set on ${config.networking.hostName}, which doesn't provide '${cap}'";
      })
      (lib.filterAttrs (_: facts: facts != {}) topology.publish);
  };

  options.lab = {
    topology = {
      # gate on a plain input, never a derived value, or the cross-host read can cycle
      provides = lib.mkOption {
        # a name outside the registry fails here at the producer
        type = lib.types.listOf (lib.types.enum (lib.attrNames caps));
        default = [];
        example = ["db-server" "db-client"];
      };

      # same plain-input rule as provides, a peer-derived fact cycles the moment two hosts read
      # each other's
      publish = lib.mkOption {
        type = lib.types.submodule {
          options = lib.mapAttrs (cap: _:
            lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
              description = "facts consumers of '${cap}' read through (topo.provider \"${cap}\").facts";
            })
          caps;
        };
        default = {};
        description = "plain facts this host publishes with a capability it provides, e.g. a port or a vip. a `vip` fact becomes the provider's endpoint";
        example = {auth-server.port = 9000;};
      };

      # same plain-input rule as provides. the declaring host is the upstream, so no ip here
      routes = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            host = lib.mkOption {
              type = lib.types.str;
              description = "the vhost FQDN, e.g. immich.mesa.tetra.cool";
              example = "immich.mesa.tetra.cool";
            };
            title = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "display name, used for the authentik app a forward_auth route gets; null = the host's first label";
              example = "qBittorrent";
            };
            appGroup = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "dashboard section of the authentik app a forward_auth route gets; empty = ungrouped";
              example = "Media";
            };
            port = lib.mkOption {
              type = lib.types.port;
              description = "the port the service listens on, on the declaring host";
              example = 2283;
            };
            scheme = lib.mkOption {
              type = lib.types.enum ["http" "https"];
              default = "http";
              description = "upstream scheme; https for services caddy must reach over TLS";
            };
            maxBodySize = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "request_body max_size for this vhost (e.g. immich's large uploads); null = caddy default";
              example = "50GB";
            };
            middlewares = lib.mkOption {
              type = lib.types.listOf (lib.types.enum ["lan_only" "forward_auth"]);
              default = [];
              description = ''
                caddy middleware imports wrapped around the reverse_proxy, applied in order:
                lan_only aborts non-LAN requests, forward_auth gates on the site's authentik
                outpost. empty = a plain public reverse_proxy.
              '';
              example = ["lan_only" "forward_auth"];
            };
            probePath = lib.mkOption {
              type = lib.types.str;
              default = "/";
              description = "path the site's blackbox probe requests; it has to return a finite 2xx response";
              example = "/status";
            };
            openFirewall = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                let _route-firewall.nix admit the site's edge hosts to this route's port.
                false for upstreams reachable another way (podman-published ports DNAT
                before the input chain ever sees them).
              '';
            };
          };
        });
        default = [];
      };
    };

    site = {
      hostOctet = lib.mkOption {
        type = lib.types.nullOr (lib.types.ints.between 1 254);
        default = null;
        description = "this host's last octet on every site VLAN it sits on, also its proxmox VMID";
        example = 130;
      };

      hostIp = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = inPrefix net.serverPrefix config.lab.site.hostOctet;
        defaultText = lib.literalExpression ''"''${config.lab.net.serverPrefix}.''${toString hostOctet}"'';
        description = "this host's IPv4 on its site's server VLAN";
        example = "10.1.10.130";
      };

      internalIp = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = inPrefix net.internalPrefix config.lab.site.hostOctet;
        defaultText = lib.literalExpression ''"''${config.lab.net.internalPrefix}.''${toString hostOctet}"'';
        description = "this host's IPv4 on the isolated internal VLAN; null = not on it";
        example = "10.1.11.130";
      };

      serverInterface = lib.mkOption {
        type = lib.types.str;
        default = "ens18";
        description = "the NIC on the site's server VLAN (proxmox slot 0 by convention)";
      };

      internalInterface = lib.mkOption {
        type = lib.types.str;
        default = "ens19";
        description = "the NIC on the isolated internal VLAN (proxmox slot 1); only meaningful when internalIp is set";
      };

      internalCidr = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = inPrefix net.internalPrefix "0/24";
        defaultText = lib.literalExpression ''"''${config.lab.net.internalPrefix}.0/24"'';
        description = "the internal VLAN's subnet; null = host belongs to no site";
        example = "10.1.11.0/24";
      };

      dataDir = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          site-scoped state root (service modules put their state under it), set in the
          site facts file. _common.nix creates it via tmpfiles, group per dataDirGroup.
          null = host belongs to no site.
        '';
        example = "/var/lib/mesa";
      };

      dataDirGroup = lib.mkOption {
        type = lib.types.str;
        default = "root";
        description = "group owning the dataDir root; media hosts set the shared media group so services co-write";
      };

      domain = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "this site's public domain, e.g. mesa.tetra.cool";
        example = "mesa.tetra.cool";
      };

      proxmoxParent = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "the proxmox node hosting this VM (for topology); set on multi-node sites";
        example = "pooltoy";
      };
    };

    # every site numbers itself 10.<site>.<vlan>.<host>, so no two sites overlap and a site is one
    # /16 to route or firewall. a site sets siteId in its facts file and the rest derives
    net = {
      siteId = lib.mkOption {
        type = lib.types.nullOr (lib.types.ints.between 1 254);
        default = null;
        description = "the second octet of every subnet at this host's site; null = host belongs to no site";
        example = 1;
      };

      siteCidr = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        readOnly = true;
        default =
          if net.siteId == null
          then null
          else "10.${toString net.siteId}.0.0/16";
        defaultText = lib.literalExpression ''"10.''${toString siteId}.0.0/16"'';
        description = "every subnet at this host's site, null when the host belongs to no site";
      };

      # the third octet is the vlan id, so an id has to stay under 256
      vlans = {
        server = lib.mkOption {
          type = lib.types.ints.between 1 4094;
          default = 10;
          description = "id of the server VLAN, routed, where the VMs' first NIC sits";
        };
        internal = lib.mkOption {
          type = lib.types.ints.between 1 4094;
          default = 11;
          description = "id of the internal VLAN, east-west only with no gateway";
        };
        trusted = lib.mkOption {
          type = lib.types.ints.between 1 4094;
          default = 20;
          description = "id of the trusted/admin VLAN";
        };
      };

      serverPrefix = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = prefixOf net.vlans.server;
        defaultText = lib.literalExpression ''"10.''${toString siteId}.''${toString vlans.server}"'';
        description = "first three octets of the server VLAN's /24";
        example = "10.1.10";
      };

      internalPrefix = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = prefixOf net.vlans.internal;
        defaultText = lib.literalExpression ''"10.''${toString siteId}.''${toString vlans.internal}"'';
        description = "first three octets of the internal VLAN's /24";
        example = "10.1.11";
      };

      gateway = lib.mkOption {
        type = lib.types.str;
        default = "${net.serverPrefix}.1";
        defaultText = lib.literalExpression ''"''${serverPrefix}.1"'';
        description = "the site router's server-VLAN address; VMs use it as default gateway and resolver";
      };

      trustedCidr = lib.mkOption {
        type = lib.types.str;
        default = "${prefixOf net.vlans.trusted}.0/24";
        defaultText = lib.literalExpression ''"10.''${toString siteId}.''${toString vlans.trusted}.0/24"'';
        description = "the trusted/admin VLAN; services that admit humans directly (psql, web UIs) allow it";
      };

      privateRanges = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = ["192.168.0.0/16" "10.0.0.0/8"];
        description = "the private v4 ranges LAN clients come from; lan-scoped defaults (bind, arr, fail2ban) read this";
      };
    };

    appliances = {
      # HAOS isn't nix-managed: its http.trusted_proxies must list the edge hosts' internal
      # addresses by hand, or every proxied request gets "400: Bad Request"
      haosIp = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "the address services reach Home Assistant OS at; null = site has no HAOS box";
      };

      haosNodeExporterPort = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = "port of the node exporter running on the HAOS box, which the site's monitoring server scrapes; null = HAOS runs none";
        example = 9100;
      };

      # keys match lab.site.proxmoxParent
      proxmoxNodes = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {};
        example = {milkfish = "10.1.10.2";};
        description = "the site's proxmox nodes as name -> server-VLAN address; the site's mon host scrapes each one's node exporter, and mesa's edge gives each a <name>.<domain> vhost";
      };
    };

    media = {
      gid = lib.mkOption {
        type = lib.types.int;
        default = 1002;
        description = "gid of the shared media group; must match on the NFS store host and all clients";
      };
      group = lib.mkOption {
        type = lib.types.str;
        default = "media";
        description = "name of the shared media group";
      };
    };

    # the half every exporter host writes. the site's monitoring server folds every host's lists
    # tailed by logging, wherever it runs
    logging = {
      fileSources = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            job = lib.mkOption {
              type = lib.types.str;
              description = "loki `job` label for this file, e.g. \"sonarr\"";
            };
            path = lib.mkOption {
              type = lib.types.str;
              description = "absolute path or glob to tail";
            };
          };
        });
        default = [];
        description = ''
          logfiles to tail in addition to the journal, for services that write to
          a file rather than stdout. alloy must be able to read them; grant access
          via extraGroups.
        '';
      };

      extraGroups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "supplementary groups alloy needs to read fileSources (e.g. \"media\")";
      };
    };

    monitoring = {
      bindAddr = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default =
          if topo.multiHost && topo.myIp != null
          then topo.myIp
          else "127.0.0.1";
        description = "address this host's exporters listen on: its fleet address on a multi-host site, loopback otherwise";
      };

      exporters = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "job name prefix, e.g. \"node\", \"nvidia\", \"cadvisor\" (the host is appended)";
            };
            port = lib.mkOption {type = lib.types.port;};
          };
        });
        default = [];
      };

      extraScrapeConfigs = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
        default = [];
      };

      dashboards = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [];
        description = "grafana dashboard packages (pkgs.grafana-dashboards.*) this host wants on its site's grafana. the server folds every site host's list into its community provider";
      };

      alerts = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "rule title, unique per site (the grafana uid is derived from it). identical registrations from multiple hosts collapse to one rule";
            };
            expr = lib.mkOption {
              type = lib.types.str;
              description = "instant promql query. one alert instance fires per returned series breaching the condition; use `== bool` comparisons to map a state to 0/1";
            };
            condition = {
              op = lib.mkOption {
                type = lib.types.enum ["gt" "lt"];
                default = "gt";
              };
              value = lib.mkOption {
                type = lib.types.number;
                default = 0;
              };
            };
            for = lib.mkOption {
              type = lib.types.str;
              default = "5m";
              description = "how long the condition must hold before the rule fires";
            };
            summary = lib.mkOption {
              type = lib.types.str;
              description = "summary annotation. go-templated: {{ $labels.x }}, {{ $values.B }} (B is the reduced query value)";
            };
            labels = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = {};
              example = {severity = "critical";};
            };
            # a vanished series usually means the exporter died, which "scrape target down" already catches
            noDataState = lib.mkOption {
              type = lib.types.enum ["OK" "NoData" "Alerting"];
              default = "OK";
            };
          };
        });
        default = [];
        description = "grafana alert rules this host wants evaluated by its site's grafana. the server folds every site host's list into one provisioned rule group";
      };

      # local, not folded across the site: a feature running next to grafana adds its own data
      grafana = {
        datasources = lib.mkOption {
          type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
          default = [];
          description = "datasources for the grafana on this host, in services.grafana.provision.datasources.settings.datasources form. nothing reads them where no grafana runs";
        };

        dashboardDirs = lib.mkOption {
          type = lib.types.listOf lib.types.path;
          default = [];
          description = "directories of dashboard JSONs for the grafana on this host. nothing reads them where no grafana runs";
        };
      };
    };

    # the client half. the server half belongs to the postgres feature
    postgres = {
      client.enable = lib.mkEnableOption "this host is a postgres client (server allow-lists its IP)";

      roles = lib.mkOption {
        default = {};
        description = "postgres roles the server on this host creates, keyed by role name";
        type = lib.types.attrsOf (lib.types.submodule {
          options = {
            passwordSecret = lib.mkOption {type = lib.types.str;};
            clauses = lib.mkOption {
              type = lib.types.attrsOf lib.types.bool;
              default = {};
            };
            owns = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
            };
          };
        });
      };
    };

    # deriving the container names instead would recurse on oci-containers.containers
    podman.autoUpdate.containerLabels = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = "labels a container sets to be kept current by podman's auto-update, set by the podman feature, empty where auto-update is off";
    };

    storage.mounts = lib.mkOption {
      default = {};
      description = "store shares to mount, keyed by share name (e.g. media, backup/postgres)";
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          mountpoint = lib.mkOption {
            type = lib.types.str;
            description = "local mount path";
            example = "/mnt/store";
          };
          gatedServices = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "services to gate on the mount via RequiresMountsFor, so they don't race the automount and operate on the empty mountpoint underneath";
          };
        };
      });
    };
  };
}
