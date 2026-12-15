# prometheus + grafana. every host runs the agent exporters, the site's server folds every
# host's registrations into its scrapes, dashboards and alerts. see README.md
{inputs, ...}: let
  # pinned: the dashboard packages sed DS_PROMETHEUS to this uid, and every alert rule queries it
  promDsUid = "prometheus";

  # the server's vhost, and a name the site's resolver must answer for the dns probe
  statsHost = domain: "stats.${domain}";
in {
  fleet.caps.monitoring.description = "the site's prometheus and grafana server";

  flake.modules.nixos = {
    monitoring-unifi = ./_unifi.nix;

    monitoring = {lib, ...}: {
      imports = [
        inputs.tetra-nurpkgs.nixosModules.grafana-dashboards
        ./_agent.nix
        (lib.modules.importApply ./_server.nix {inherit statsHost;})
        ./_appliances.nix
        (lib.modules.importApply ./_alerting.nix {inherit promDsUid;})
        (lib.modules.importApply ./_blackbox.nix {inherit statsHost;})
        ./_local.nix
        (lib.modules.importApply ./_grafana.nix {inherit promDsUid;})
      ];

      options.lab.monitoring = {
        server.enable =
          lib.mkEnableOption "the monitoring server (prometheus + grafana). one per site";

        local.enable =
          lib.mkEnableOption "a loopback-only prometheus + grafana on this host, a resource monitor for interactive machines. scrapes only this host's own registered exporters";
      };
    };
  };
}
