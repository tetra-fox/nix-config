# every host: the exporters the site's server scrapes, and the dashboards and alerts that
# go with them
{
  config,
  pkgs,
  ...
}: let
  inherit (config.lab.monitoring) bindAddr;
  inherit (config.services.prometheus) exporters;
in {
  # without this the systemd_unit_ip_{egress,ingress}_bytes series are all zero
  systemd.settings.Manager.DefaultIPAccounting = true;

  services.prometheus.exporters.node = {
    enable = true;
    listenAddress = bindAddr;
    # no systemd collector, the systemd exporter below is the one source for unit state
    enabledCollectors = ["processes"];
  };

  services.prometheus.exporters.systemd = {
    enable = true;
    listenAddress = bindAddr;
    extraFlags = [
      # these unit types never fail on their own and no alert or dashboard reads them
      "--systemd.collector.unit-exclude=.+[.](device|target|slice|scope)"
      "--systemd.collector.enable-restart-count"
      "--systemd.collector.enable-ip-accounting"
    ];
  };

  lab.monitoring = {
    exporters = [
      {
        name = "node";
        inherit (exporters.node) port;
      }
      {
        name = "systemd";
        inherit (exporters.systemd) port;
      }
    ];

    dashboards = with pkgs.grafana-dashboards; [
      node-exporter-full
      systemd-exporter
    ];

    alerts = [
      {
        name = "scrape target down";
        expr = "up == bool 0";
        summary = "prometheus can't scrape {{ $labels.job }} on {{ $labels.instance }}";
        labels.severity = "critical";
      }
      {
        name = "systemd unit failed";
        expr = ''max by (name, instance) (systemd_unit_state{state="failed"})'';
        summary = "{{ $labels.name }} on {{ $labels.instance }} is failed";
        labels.severity = "warning";
      }
      {
        # zfs excluded: datasets share the pool, the pool capacity alert covers it
        name = "filesystem filling up";
        # round() here and below so summaries render "85.3%" not a 16-digit float
        expr = ''round(100 * (1 - node_filesystem_avail_bytes{fstype!~"tmpfs|ramfs|zfs"} / node_filesystem_size_bytes{fstype!~"tmpfs|ramfs|zfs"}), 0.1)'';
        condition.value = 85;
        for = "30m";
        summary = "{{ $labels.mountpoint }} on {{ $labels.instance }} is {{ $values.B }}% full";
        labels.severity = "warning";
      }
      {
        # event alert: the 15m window keeps it visible, a pending period only delays it
        name = "oom kills";
        expr = "round(increase(node_vmstat_oom_kill[15m]))";
        for = "0s";
        summary = "{{ $values.B }} oom kill(s) on {{ $labels.instance }} in the last 15m, check the journal";
        labels.severity = "warning";
      }
      {
        # Restart=always crash loops never reach the failed state, this catches them
        name = "service flapping";
        expr = "round(increase(systemd_service_restart_total[1h]))";
        condition.value = 3;
        for = "0s";
        summary = "{{ $labels.name }} on {{ $labels.instance }} restarted {{ $values.B }} times in the last hour";
        labels.severity = "warning";
      }
      {
        # etcd leases, patroni ttls and dnssec signing all assume sane clocks
        name = "clock out of sync";
        expr = "node_timex_sync_status == bool 0";
        for = "15m";
        summary = "clock on {{ $labels.instance }} is not ntp-synced";
        labels.severity = "warning";
      }
    ];
  };
}
