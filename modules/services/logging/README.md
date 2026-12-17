# logging

follows the monitoring module's server/agent split:

- **agent** (`lab.logging.enable = true`, any host): grafana-alloy reads the systemd
  journal (+ optional file sources) and ships logs to its site's loki.
- **server** (the host providing the site's `monitoring` capability): runs loki, adds it
  as a grafana datasource, and ships the log dashboards, both through
  `lab.monitoring.grafana.*`.

an agent finds its site's loki through `topo.provider "monitoring"`: alloy's `loki.write` endpoint (`LOKI_HOST`) is the server's own bind address on the server
(`127.0.0.1` on a single-host site) and the site server's IP on a remote agent. two servers
in a site fail eval on the agents.

one journal source catches everything. native services log to the journal by
definition, and oci-containers run as `podman-<name>.service` whose conmon output
also lands in the journal. so there is no per-service or per-container config: turn it
on and queries like `{unit="caddy.service"}` or `{unit=~"podman-.*"}` (all containers)
just work in grafana's explore tab.

```nix
{ modules, ... }: {
  imports = [
    modules.services.monitoring.system
    modules.services.logging.system
  ];

  lab.logging.enable = true;            # this host ships its logs
  # loki itself only comes up on the site's monitoring server.
}
```

a single-host site (e.g. `fairlane`) ships to its own loopback loki. a multi-host site
(e.g. `mesa`: `mesa-svc-NN` agents + `mesa-mon-01` server) has the agents ship to the
server's loki over the network -- the agent's `LOKI_HOST` derives the server's IP, the
server's loki binds the site IP (firewall-gated to the site's agents), and same-box
grafana reaches it there too. loki state goes under `lab.site.dataDir`.

## dashboards

two provisioned dashboards land in grafana under the `extra-0` provider:

- **Logs** (`logs-journal`) - every journal unit. host + unit dropdowns and a free-text
  search box; pick a unit from the dropdown instead of typing a query. a "log volume by
  level" bar panel up top so errors stand out at a glance
- **Container Logs** (`logs-containers`) - same idea, pre-scoped to `unit=~"podman-.*"` so
  the dropdown only lists containers (the *arr stack, jellyfin, etc.)

both select the loki datasource via a `datasource` template variable rather than a
hardcoded uid, since the provisioned datasource gets an auto-assigned uid. edit the JSON
in `dashboards/`; grafana reloads provisioned dashboards every 60s. for one-off poking,
Explore is still faster than touching these.

## the alloy config is a real file

`config.alloy` is plain alloy, no nix interpolation. hostname and the loki endpoint come
from the environment via `sys.env("HOSTNAME")` / `sys.env("LOKI_HOST")` /
`sys.env("LOKI_PORT")`, set on the alloy unit by `logging.nix` (`LOKI_HOST` is the server's
bind address, the derived server IP on an agent). keeping it nix-free means `alloy fmt` and
the editor extension lint exactly what alloy parses. validate locally with:

```sh
alloy fmt modules/services/logging/config.alloy        # formatting
alloy validate modules/services/logging/config.alloy   # needs HOSTNAME, LOKI_HOST, LOKI_PORT in env
```

## options

- `lab.logging.enable` - this host ships its logs (alloy). loki itself only comes up on
  the site's monitoring server. loki listens on 3100.
- `lab.logging.{fileSources,extraGroups}` - contract options any feature sets: extra
  logfiles to tail and the groups alloy needs to read them

## gotchas

- promtail reached EOL and was removed from nixpkgs; alloy is the vendor-pointed
  successor. the journald-to-loki pipeline is the same shape, written in alloy's config
  language instead of promtail yaml
- loki binds loopback single-host, the site IP multi-host (gated to the site's agents by
  a source-scoped nftables rule; the base profile enables the nftables backend
  fleet-wide). same-box grafana queries it on the same address
- `services.loki.dataDir` wants an absolute path (unlike `prometheus.stateDir` which is
  relative to /var/lib), so it takes `siteData` directly, not the stripped prefix
- retention is 31 days (`limits_config.retention_period = "744h"`) with the compactor
  doing the deletes; finite disk on the mon box
- apps that log to a file inside their container instead of stdout (some *arr apps) won't
  be in the journal; their container stdout still is. add a file-based alloy source if you
  need those specific logs
