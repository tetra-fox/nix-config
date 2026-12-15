# the site's appliances run no nix, so their node exporters come from the site facts instead
# of a host's registrations
{
  config,
  lib,
  ...
}: let
  cfg = config.lab.monitoring;
  inherit (config.lab.appliances) proxmoxNodes haosIp haosNodeExporterPort;

  proxmoxNodeJob = name: "node-${name}";
  proxmoxJobs = lib.concatMapStringsSep "|" proxmoxNodeJob (lib.attrNames proxmoxNodes);
in {
  config = lib.mkIf cfg.server.enable (lib.mkMerge [
    (lib.mkIf (proxmoxNodes != {}) {
      lab.monitoring = {
        extraScrapeConfigs =
          lib.mapAttrsToList (name: ip: {
            job_name = proxmoxNodeJob name;
            static_configs = [{targets = ["${ip}:9100"];}];
          })
          proxmoxNodes;

        # the lvm metrics come from a hand-installed prometheus-node-exporter-lvm.timer on each
        # proxmox node running debian's lvm-prom-collector -t. a full thin pool pauses every vm
        # on the node
        alerts = [
          {
            name = "thin pool filling up";
            expr = "round(node_lvm_thin_pools_allocated, 0.1)";
            condition.value = 85;
            for = "15m";
            summary = "thin pool in vg {{ $labels.vgroup }} on {{ $labels.instance }} is {{ $values.B }}% allocated";
            labels.severity = "critical";
          }
          {
            name = "thin pool metadata filling up";
            expr = "round(node_lvm_thin_pools_metadata, 0.1)";
            condition.value = 80;
            for = "15m";
            summary = "thin pool metadata in vg {{ $labels.vgroup }} on {{ $labels.instance }} is {{ $values.B }}% used";
            labels.severity = "critical";
          }
          {
            # without this a dead collector timer makes the two rules above go quiet instead of firing
            name = "lvm metrics stale";
            expr = ''round((time() - node_textfile_mtime_seconds{file=~".*/lvm.prom"}) / 60)'';
            condition.value = 10;
            for = "0s";
            summary = "lvm.prom on {{ $labels.instance }} hasn't been rewritten in {{ $values.B }} minutes, check prometheus-node-exporter-lvm.timer";
            labels.severity = "warning";
          }
          {
            # a hung node panics or gets reset by the tco watchdog and comes back by itself, so a
            # reboot nobody ran is the only sign it crashed. uptime, not changes(): the outage gap
            # can be longer than any window
            name = "proxmox node rebooted";
            expr = ''round((time() - node_boot_time_seconds{job=~"${proxmoxJobs}"}) / 60)'';
            condition = {
              op = "lt";
              value = 30;
            };
            for = "0s";
            summary = "{{ $labels.job }} booted {{ $values.B }} minutes ago. if nobody rebooted it, it crashed: check /var/lib/systemd/pstore and journalctl -b -1 on it";
            labels.severity = "warning";
          }
        ];
      };
    })

    (lib.mkIf (haosIp != null && haosNodeExporterPort != null) {
      lab.monitoring.extraScrapeConfigs = [
        {
          job_name = "node-haos";
          static_configs = [{targets = ["${haosIp}:${toString haosNodeExporterPort}"];}];
        }
      ];
    })
  ]);
}
