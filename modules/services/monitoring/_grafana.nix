# what the server's and the local grafana share: plugins, datasources and dashboards
{promDsUid}: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.lab.monitoring;
in {
  config = lib.mkIf (cfg.server.enable || cfg.local.enable) {
    services = {
      grafana-dashboards.extras = cfg.grafana.dashboardDirs;

      grafana = {
        enable = true;

        settings = {
          server.http_port = 3000;
          analytics = {
            reporting_enabled = false;
            check_for_updates = false;
          };
        };

        # grafana 13.2 moved the prometheus and loki datasources out of core
        declarativePlugins = with pkgs.grafanaPlugins; [grafana-clock-panel prometheus loki];

        provision = {
          enable = true;
          datasources.settings = {
            prune = true;
            datasources =
              [
                {
                  name = "prometheus";
                  type = "prometheus";
                  access = "proxy";
                  url = "http://localhost:${toString config.services.prometheus.port}";
                  isDefault = true;
                  uid = promDsUid;
                  # $__rate_interval assumes 15s scrapes unless told
                  jsonData.timeInterval = config.services.prometheus.globalConfig.scrape_interval;
                }
              ]
              ++ cfg.grafana.datasources;
          };
        };
      };
    };
  };
}
