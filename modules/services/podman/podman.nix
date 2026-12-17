_: {
  flake.modules.nixos.podman = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.lab.podman;
  in {
    options.lab.podman = {
      autoUpdate.enable = lib.mkEnableOption "podman-auto-update timer (nightly pull+recreate of containers labelled io.containers.autoupdate=registry)";

      cadvisor = {
        enable = lib.mkEnableOption "cadvisor container metrics";
        port = lib.mkOption {
          type = lib.types.port;
          # off upstream's 8080, which sabnzbd takes
          default = 8081;
          description = "cadvisor's listen port";
        };
      };
    };

    config = {
      lab.podman.autoUpdate.containerLabels = lib.mkIf cfg.autoUpdate.enable {
        "io.containers.autoupdate" = "registry";
      };

      services.cadvisor = lib.mkIf cfg.cadvisor.enable {
        enable = true;
        port = cfg.cadvisor.port;
        listenAddress = config.lab.monitoring.bindAddr;
      };

      lab.monitoring = lib.mkIf cfg.cadvisor.enable {
        exporters = [
          {
            name = "cadvisor";
            port = cfg.cadvisor.port;
          }
        ];
        # follows cadvisor to whichever grafana covers this host
        dashboards = [pkgs.grafana-dashboards.cadvisor];
      };

      virtualisation = {
        podman = {
          enable = true;
          dockerCompat = true;
          dockerSocket.enable = true;
          autoPrune = {
            enable = true;
            # UTC, see SCHEDULE.md
            dates = "Mon 13:00";
            # without --all, images podman-auto-update replaced are never pruned
            flags = ["--all"];
          };
        };
        oci-containers.backend = "podman";
      };

      # images, containers and named volumes
      environment.persistence.main.directories = ["/var/lib/containers"];

      # systemd.packages skips the [Install] section
      systemd.timers.podman-auto-update = lib.mkIf cfg.autoUpdate.enable {
        wantedBy = ["timers.target"];
        # upstream's midnight UTC restarts containers mid-evening. "" clears the inherited value.
        # see SCHEDULE.md
        timerConfig.OnCalendar = ["" "12:00"];
      };

      users.users.${config.lab.user}.extraGroups = ["podman"];

      # containers reach native host services without those ports opening to the LAN
      networking.firewall.trustedInterfaces = ["podman0"];
    };
  };
}
