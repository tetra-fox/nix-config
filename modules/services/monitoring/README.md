# monitoring

prometheus + grafana. every importing host runs node-exporter and systemd-exporter, and one
host per site scrapes the site and serves grafana at `stats.<lab.site.domain>`.

```nix
# nixos = config.flake.modules.nixos. the server profile already imports nixos.monitoring
{
  imports = [nixos.monitoring nixos.monitoring-unifi];

  lab.monitoring = {
    # one host per site. every other host only runs the exporters
    server.enable = true;
    telegram.enable = true;
    unifi.enable = true;
  };
}
```

## roles

| Role | Option | Description |
|---|---|---|
| agent | none, the import | node-exporter, systemd-exporter, their dashboards and baseline alerts |
| server | `lab.monitoring.server.enable` | prometheus, grafana, blackbox probes and appliance scrapes |
| local | `lab.monitoring.local.enable` | prometheus + grafana on loopback, this host's exporters only |

- a site is the hostname prefix: `mesa-svc-01` and `mesa-mon-01` share site `mesa`
- the server scrapes every 60 seconds and caps the tsdb at 8GB. a second server in a site
  fails eval
- local scrapes every 5 seconds, gives anonymous visitors admin, and opens on
  node-exporter-full at `http://localhost:3000`. it fails eval next to `server.enable`

## registries

a feature registers what it exposes without importing this module (`nixos.zfs`,
`nixos.nvidia`). the server reads every site host's lists through `topo.siteValues`.

- `lab.monitoring.exporters`: `{name, port}`. one scrape job per name, `instance` is the
  hostname
- `lab.monitoring.dashboards`: `pkgs.grafana-dashboards.*` packages (grafana.com dashboards
  pinned in `tetra-nurpkgs`), deduplicated by store path
- `lab.monitoring.alerts`: rules rendered into one provisioned grafana group, folder `fleet`,
  evaluated every 60 seconds

```nix
lab.monitoring.alerts = [
  {
    name = "filesystem filling up";
    expr = "round(100 * (1 - node_filesystem_avail_bytes / node_filesystem_size_bytes), 0.1)";
    condition.value = 85; # op defaults to "gt", value to 0
    for = "30m"; # default "5m"
    summary = "{{ $labels.mountpoint }} on {{ $labels.instance }} is {{ $values.B }}% full";
    labels.severity = "warning";
  }
];
```

- one alert instance fires per series breaching the condition. `== bool` turns a state into
  0/1 (`up == bool 0`)
- identical registrations from several hosts collapse to one rule. the same name with a
  different body fails eval

## server

- `_blackbox.nix` probes the paths users hit: https for every route in the site's registry (a forward_auth
  route passes on the outpost's 302, the probe doesn't follow it into a login flow), a
  dns query at the resolver endpoint, a tcp connect to the db endpoint on 5432. alerts:
  `probe failed`, `tls certificate expiring` under 14 days
- `_appliances.nix` scrapes from site facts: one `node-<name>` job per
  `lab.appliances.proxmoxNodes` entry with thin-pool, stale-lvm-metrics and unexpected-reboot
  alerts, and `node-haos` when `lab.appliances.haosIp` and `haosNodeExporterPort` are set
- any other target goes in `lab.monitoring.extraScrapeConfigs` on the server host
- `_alerting.nix` provisions the rules, and with `telegram.enable` a telegram contact point,
  a policy routing every alert to it and the message template
- `_unifi.nix` (`nixos.monitoring-unifi`) runs unpoller with its scrape job and dashboards,
  and asserts a prometheus on the same host
- the host adds oauth: `services.grafana.settings."auth.generic_oauth"` and its client-secret
  sops secret (see `modules/hosts/mesa-mon-01/_monitoring.nix`). the module sets `root_url`

| Secret | Option |
|---|---|
| `grafana/secret_key`, `grafana/admin/password` | `server.enable` |
| `telegram/bot_token`, `telegram/chat_id` | `telegram.enable` |
| `unpoller/password` | `unifi.enable` |

## options

| Option | Default | Description |
|---|---|---|
| `lab.monitoring.server.enable` | `false` | the site's monitoring server, prometheus + grafana. one per site |
| `lab.monitoring.local.enable` | `false`, `true` in the workstation profile | loopback prometheus + grafana scraping this host only |
| `lab.monitoring.telegram.enable` | `false` | telegram contact point and the policy routing every alert to it |
| `lab.monitoring.retiredAlerts` | `[]` | names of removed rules for grafana to delete, set on the server host |
| `lab.monitoring.unifi.enable` | `false` | unpoller metrics and dashboards (`nixos.monitoring-unifi`) |
| `lab.monitoring.unifi.controllerUrl` | `https://<lab.net.gateway>` | UniFi controller URL to poll |
| `lab.monitoring.exporters` | `[]` | `{name, port}` of each exporter this host runs |
| `lab.monitoring.bindAddr` | read-only | address exporters listen on: the fleet address on a multi-host site, loopback otherwise |
| `lab.monitoring.dashboards` | `[]` | `pkgs.grafana-dashboards.*` packages for the site's grafana |
| `lab.monitoring.alerts` | `[]` | alert rules for the site's grafana to evaluate |
| `lab.monitoring.extraScrapeConfigs` | `[]` | extra prometheus scrape jobs, read where prometheus runs |
| `lab.monitoring.grafana.datasources` | `[]` | datasources for the grafana on this host |
| `lab.monitoring.grafana.dashboardDirs` | `[]` | directories of dashboard JSON for the grafana on this host |

- the last seven are fleet contract options (`modules/platform/fleet/_contract.nix`), which
  every host has
- logging adds loki and its dashboards through `lab.monitoring.grafana.*`

## gotchas

- exporters bind `lab.monitoring.bindAddr`: loopback on a single-host site (`hara`), the
  host's fleet address otherwise (`mesa`, `fairlane`). the fleet module opens each registered
  port to the site's server only. the rules are `extraInputRules`, which the iptables backend
  ignores, and the base profile enables nftables
- the server's grafana binds the same address. its `lab.topology.routes` entry gives the
  edge the upstream and opens the port to the edge
- everything read across hosts is a plain input option (`lab.site.*`,
  `lab.topology.provides`, the registration lists). reading a peer's scrape configs or
  another derived value is an eval cycle
- provisioned rules are read-only in the grafana UI. grafana keeps one that vanishes from the
  file, and the uid is hashed from the name, so a removed or renamed rule's old name goes in
  `lab.monitoring.retiredAlerts`
- telegram messages use html parse mode. summaries keep `<`, `>` and `&` out and `round()`
  any float they template
- rules default to `noDataState = "OK"`: a vanished series usually means a dead exporter,
  which `scrape target down` reports
- `DefaultIPAccounting` is set on every host. without it the `systemd_unit_ip_*_bytes` series
  are all zero
- NixOS 26.05 dropped the default for `security.secret_key`. the server reads it from the
  `grafana/secret_key` sops secret through `$__file{...}`
