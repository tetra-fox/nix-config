# alloy on every host ships the journal to its site's loki, which runs next to the site's
# grafana on the monitoring server. see README.md
{fleet, ...}: {
  flake.modules.nixos.logging = {
    config,
    lib,
    topo,
    ...
  }: let
    siteData = config.lab.site.dataDir;
    cfg = config.lab.logging;
    hn = config.networking.hostName;
    lokiPort = 3100;
    # loki.dataDir wants a full path, unlike prometheus.stateDir which is relative to /var/lib
    lokiStateDir = "${siteData}/loki";

    monitoring = topo.provider "monitoring";
    isServer = lib.elem hn monitoring.hosts;

    # same-box consumers use this address too, it routes over loopback so the nftables rule
    # only gates remote agents
    lokiListen = config.lab.monitoring.bindAddr;

    lokiHost =
      if isServer
      then lokiListen
      else monitoring.endpoint;

    agentIps = lib.filter (ip: ip != null) (map topo.ipOf (lib.remove hn topo.hostsInSite));

    fileSourceBlocks =
      lib.concatMapStrings (s: ''

        local.file_match "${s.job}" {
          path_targets = [{ __path__ = "${s.path}", job = "${s.job}" }]
        }

        loki.source.file "${s.job}" {
          targets    = local.file_match.${s.job}.targets
          forward_to = [loki.process.app_level.receiver]
        }
      '')
      cfg.fileSources;

    fileProcessBlock = ''

      loki.process "app_level" {
        // arr format: 2026-06-27 06:49:35.8|Info|Component|message
        stage.regex {
          expression = "^[^|]+\\|(?P<level>[A-Za-z]+)\\|"
        }
        stage.labels {
          values = { level = "" }
        }
        forward_to = [loki.write.local.receiver]
      }
    '';
  in {
    options.lab.logging.enable = lib.mkEnableOption "loki + alloy. alloy ships the journal to the site's loki, which runs on the monitoring server";

    config = lib.mkMerge [
      # agent
      (lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = isServer || monitoring.hosts != [];
            message = "lab.logging on '${hn}': site '${topo.mySite}' has no monitoring server for alloy to ship to. set lab.monitoring.server.enable on one of its hosts";
          }
        ];

        services.alloy.enable = true;

        environment.etc."alloy/config.alloy".source = ./config.alloy;

        # alloy merges every *.alloy in the dir, so this can forward to config.alloy's loki.write
        environment.etc."alloy/file-sources.alloy" = lib.mkIf (cfg.fileSources != []) {
          text = fileSourceBlocks + fileProcessBlock;
        };

        systemd.services.alloy = {
          environment = {
            HOSTNAME = hn;
            LOKI_HOST = lokiHost;
            LOKI_PORT = toString lokiPort;
          };
          # appends to the module's systemd-journal group
          serviceConfig.SupplementaryGroups = cfg.extraGroups;
        };
      })

      # server
      (lib.mkIf (cfg.enable && isServer) {
        services.loki = {
          enable = true;
          dataDir = lokiStateDir;
          configuration = {
            server = {
              http_listen_address = lokiListen;
              http_listen_port = lokiPort;
              # alloy ships over http
              grpc_listen_port = 0;
            };

            auth_enabled = false;

            common = {
              ring.kvstore.store = "inmemory";
              replication_factor = 1;
              path_prefix = lokiStateDir;
              storage.filesystem = {
                chunks_directory = "${lokiStateDir}/chunks";
                rules_directory = "${lokiStateDir}/rules";
              };
            };

            schema_config.configs = [
              {
                from = "2024-01-01";
                store = "tsdb";
                object_store = "filesystem";
                schema = "v13";
                index = {
                  prefix = "index_";
                  period = "24h";
                };
              }
            ];

            limits_config.retention_period = "744h";
            compactor = {
              working_directory = "${lokiStateDir}/compactor";
              retention_enabled = true;
              delete_request_store = "filesystem";
            };
          };
        };

        lab.monitoring.grafana = {
          datasources = [
            {
              name = "loki";
              type = "loki";
              access = "proxy";
              url = "http://${lokiListen}:${toString lokiPort}";
            }
          ];
          dashboardDirs = [./dashboards];
        };

        # this site's agents only
        networking.firewall.extraInputRules = lib.mkIf (agentIps != []) (
          fleet.allow-from agentIps [lokiPort]
        );
      })
    ];
  };
}
