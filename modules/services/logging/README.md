# logging

alloy ships each host's journal to the site's loki, which runs next to grafana on the site's
monitoring server.

```nix
# nixos = config.flake.modules.nixos. the server profile does both lines already
{
  imports = [nixos.monitoring nixos.logging];

  lab.logging.enable = true;
}
```

- **agent** (`lab.logging.enable`, any host): grafana-alloy reads the systemd journal and
  any `lab.logging.fileSources`, and ships to the site's loki
- **server** (the host providing the site's `monitoring` capability): also runs loki on port
  3100 and adds its datasource and dashboards through `lab.monitoring.grafana.*`

alloy ships to `LOKI_HOST`: the host's own `lab.monitoring.bindAddr` on the server,
`(topo.provider "monitoring").endpoint` on any other host. two servers in a site fail eval.

the journal covers native units and oci-containers (`podman-<name>.service`), so
`{unit="caddy.service"}` and `{unit=~"podman-.*"}` need no per-service config.

on a single-host site alloy ships to loki on loopback. on a multi-host site (`mesa`,
`fairlane`) loki binds the server's fleet address, and a source-scoped nftables rule opens
its port to the site's other hosts only. grafana on the same host queries it at that address.
loki state goes under `lab.site.dataDir`.

## dashboards

| Dashboard | uid | Scope |
|---|---|---|
| Logs | `logs-journal` | every journal unit, by host and unit |
| Container Logs | `logs-containers` | `unit=~"podman-.*"` |
| App Logs | `logs-apps` | the files from `lab.logging.fileSources`, by app and level |

- each picks loki through a `datasource` template variable, since the provisioned datasource
  has no fixed uid
- the JSON lives in `dashboards/` and reaches grafana on deploy, under the `extra-0` provider

## alloy config

`config.alloy` is plain alloy with no nix interpolation, so `alloy fmt` and the editor
extension lint what alloy parses. `logging.nix` sets `HOSTNAME`, `LOKI_HOST` and `LOKI_PORT`
on the alloy unit, and the file reads them through `sys.env`.

file sources render to `/etc/alloy/file-sources.alloy`, which alloy merges with
`config.alloy`. a `level` label is parsed from `date|Level|component|message` lines.

```sh
alloy fmt modules/services/logging/config.alloy
# needs HOSTNAME, LOKI_HOST and LOKI_PORT in the environment
alloy validate modules/services/logging/config.alloy
```

## options

| Option | Default | Description |
|---|---|---|
| `lab.logging.enable` | `false` | ship this host's journal to the site's loki with alloy, and run loki on the monitoring server |
| `lab.logging.fileSources` | `[]` | `{job, path}` logfiles to tail in addition to the journal |
| `lab.logging.extraGroups` | `[]` | supplementary groups alloy needs to read `fileSources` |

- the last two are fleet contract options (`modules/platform/fleet/_contract.nix`), so any
  feature sets them

## gotchas

- retention is 31 days (`limits_config.retention_period = "744h"`), deleted by the compactor
- an app that logs to a file is outside the journal.
  `lab.logging.fileSources = [{job = "sonarr"; path = "/path/to/sonarr.txt";}]` tails it,
  and `lab.logging.extraGroups` gives alloy a group that can read it. the arr stack sets both
