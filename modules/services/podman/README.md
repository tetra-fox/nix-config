# podman

podman + oci-containers backend, plus the firewall trust rule that lets containers reach native host services (e.g. postgres) without exposing those ports to the LAN. `dockerCompat` aliases the `docker` cli to podman and `dockerSocket` exposes the Docker-API socket for tooling.

optional sidecars: podman-auto-update (nightly pull+recreate) and cadvisor (container metrics onto the observability bus).

```nix
# nixos = config.flake.modules.nixos
{
  imports = [nixos.podman];
  lab.podman = {
    autoUpdate.enable = true; # nightly pull+recreate of labelled containers, for servers
    cadvisor.enable = true; # container metrics for prometheus
  };
}
```

## options (`lab.podman.*`)

| Option | Default | Description |
|---|---|---|
| `autoUpdate.enable` | `false` | the `podman-auto-update` timer |
| `autoUpdate.containerLabels` | `{}` | labels a container module spreads into its `labels` to be auto-updated |
| `cadvisor.enable` | `false` | cadvisor, with its scrape and dashboard on the observability bus |
| `cadvisor.port` | `8081` | cadvisor's listen port |

- the auto-update run pulls newer images for labelled containers, recreates them, then prunes old images
- this module sets `containerLabels`. it carries `io.containers.autoupdate=registry` when `autoUpdate.enable` is set, and is empty otherwise
- `cadvisor.port` is off upstream's 8080, which sabnzbd takes

## gotchas

- the firewall trusts `podman0` (the default network), so any container on it can hit native host services. pg_hba and app-layer auth still apply. containers reach the host via `--add-host=name:host-gateway`. a postgres on the same host sees the container's source IP in `10.88.0.0/16`, so that range goes in `lab.postgres.extraAllowedCidrs`
- cadvisor lives in this module because it is a container-runtime concern. its scrape and dashboard go onto the observability bus, so a workstation can import podman without the monitoring stack
- podman-auto-update runs daily at 12:00 UTC (see `SCHEDULE.md`), plus upstream's random delay of up to 15 minutes. it only touches containers carrying the autoupdate label, so each container module spreads `autoUpdate.containerLabels` into its `labels`
- podman logs to journald by default, so there are no docker-style log rotation settings. the journal's own rotation applies
