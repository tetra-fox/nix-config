# arr-stack

\*arr media stack. sonarr, radarr, prowlarr, qbittorrent, sabnzbd, recyclarr, and optionally reseek (soulseek).

sonarr, radarr, prowlarr, qbittorrent and (when enabled) reseek run inside a wireguard netns (`vpnNamespaces.wg` from `vpn-confinement`). each unit requires `wg.service` and stops with it, so nothing runs without the tunnel. sabnzbd stays in the main namespace, since usenet needs no vpn.

the arrs keep their state in the site's postgres. the host needs a db on its site (a host providing `db-server` or `db-ha-node`) and a media share (`lab.storage.mounts.media`). evaluation fails with a message naming whichever is missing.

```nix
# nixos = config.flake.modules.nixos
{
  imports = [nixos.arr-stack];
  lab.storage.mounts.media.mountpoint = "/mnt/media";
  lab.arrStack.torrentingPort = 42924; # the port the vpn provider forwards
}
```

## options (`lab.arrStack.*`)

| Option | Default | Description |
|---|---|---|
| `torrentsPath` | `<media mountpoint>/torrents` | qbittorrent's download dir |
| `nzbPath` | `<media mountpoint>/nzb` | sabnzbd's download dir |
| `torrentingPort` | `null` | qbittorrent's listen port, forwarded by the vpn provider |
| `lanProxyPorts` | `{sonarr=8989; radarr=7878; prowlarr=9696; qbittorrent=8888;}` | host ports DNAT'd into the netns |
| `wgMtu` | `1320` | MTU of the wg interface, written as the MTU line of wg.conf |
| `sabnzbdHostWhitelist` | `[]` | extra hostnames for sabnzbd's `host_whitelist` |
| `reseek.enable` | `false` | the soulseek daemon, in the vpn netns |
| `reseek.soulseekPort` | none | reseek's listen port, a second port the vpn provider forwards |

- the arr dbs store `torrentsPath` and `nzbPath`, so moving them marks every item missing
- with `torrentingPort` at `null`, qbittorrent picks its own port and no peer can connect in
- only the site's edge hosts can reach the `lanProxyPorts`
- `wgMtu`'s default is tuned for AirVPN. without the MTU line VPN-Confinement derives one from the host route, minus 80
- the hostname caddy proxies sabnzbd under has to be in `sabnzbdHostWhitelist`, or requests fail with "Hostname verification failed"
- `reseek.soulseekPort` has to be set once `reseek.enable` is

## gotchas

- VPN-Confinement caps namespace names at 7 chars (the name becomes the unit and interface suffix). this stack uses `wg`.
- the arrs reach the db outside the tunnel. the db address is in the netns `allowedEgress`, masqueraded to this host's address, which the db allow-lists.
- the arr db role is published as a `db-client` fact. the site's db host creates it.
- `services.prowlarr` takes no env file, so the prowlarr unit is defined here directly.
- qbittorrent's `ResumeDataStorageType` is pinned to `Legacy` (`.fastresume` on disk, easier to back up).
- recyclarr runs daily with a fixed quality-profile and custom-format policy in `_recyclarr.nix`. change the policy there.
- qbittorrent state (BT_backup, RSS, GeoDB) lives under `<site dataDir>/qbittorrent` and isn't nix-managed.
- prowlarr's indexer config lives in postgres. download clients and the jellyfin notification are reconciled from nix (`reconcile.sh`).
- the jellyfin rescan notification and its api key only work when jellyfin runs on the same host, because the netns reaches the host only over the veth bridge.
