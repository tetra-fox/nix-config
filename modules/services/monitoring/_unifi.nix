# unpoller scraped by the prometheus on this host, so it goes where that prometheus runs
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.lab.monitoring.unifi;
  hn = config.networking.hostName;
  inherit (config.services.prometheus.exporters.unpoller) listenAddress port;
in {
  options.lab.monitoring.unifi = {
    enable = lib.mkEnableOption "UniFi (unpoller) metrics + dashboards";

    controllerUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://${config.lab.net.gateway}";
      defaultText = lib.literalExpression ''"https://''${config.lab.net.gateway}"'';
      description = "UniFi controller URL to poll. the site's router runs the controller by default";
      example = "https://192.168.10.1";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.services.prometheus.enable;
        message = "lab.monitoring.unifi on '${hn}' needs a prometheus on the same host to scrape unpoller";
      }
    ];

    sops.secrets."unpoller/password" = {
      owner = "unpoller-exporter";
      group = "unpoller-exporter";
      restartUnits = ["prometheus-unpoller-exporter.service"];
    };

    # controller side: "Local Only User", limited admin / view only
    services.prometheus.exporters.unpoller = {
      enable = true;
      listenAddress = "127.0.0.1";
      log.quiet = true;
      controllers = [
        {
          url = cfg.controllerUrl;
          user = "unpoller";
          pass = config.sops.secrets."unpoller/password".path;
          verify_ssl = false;
          save_dpi = true;
        }
      ];
    };

    services.prometheus.scrapeConfigs = [
      {
        job_name = "unpoller-${hn}";
        static_configs = [{targets = ["${listenAddress}:${toString port}"];}];
      }
    ];

    lab.monitoring.dashboards = with pkgs.grafana-dashboards; [
      unpoller-uap-prometheus
      unpoller-clients-prometheus
      unpoller-usw-prometheus
      unpoller-clients-dpi-prometheus
      unpoller-usg-prometheus
      unpoller-network-prometheus
      unpoller-pdu-prometheus
    ];
  };
}
