# loopback-only prometheus + grafana, a resource monitor for interactive hosts
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.lab.monitoring;
in {
  config = lib.mkIf cfg.local.enable {
    assertions = [
      {
        assertion = !cfg.server.enable;
        message = "lab.monitoring: local.enable and server.enable both configure this host's prometheus + grafana, keep one";
      }
    ];

    services = {
      grafana-dashboards.community = cfg.dashboards;

      prometheus = {
        enable = true;
        listenAddress = "127.0.0.1";
        # used as a task manager, a spike shorter than the scrape interval never shows
        globalConfig.scrape_interval = "5s";
        scrapeConfigs =
          map (e: {
            job_name = e.name;
            static_configs = [
              {
                targets = ["${cfg.bindAddr}:${toString e.port}"];
                labels.instance = config.networking.hostName;
              }
            ];
          })
          cfg.exporters
          ++ cfg.extraScrapeConfigs;
      };

      grafana.settings = {
        server.http_addr = "127.0.0.1";
        # loopback on a single-user machine, no login
        "auth.anonymous" = {
          enabled = true;
          org_role = "Admin";
        };
        auth = {
          disable_login_form = true;
          disable_signout_menu = true;
        };
        # only encrypts stored datasource credentials, and there are none
        security.secret_key = "local-resource-monitor";
        dashboards.default_home_dashboard_path = "${pkgs.grafana-dashboards.node-exporter-full}";
      };
    };
  };
}
