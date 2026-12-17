# arr-stack

\*arr media stack. sonarr, radarr, prowlarr, qbittorrent, sabnzbd, recyclarr, and optionally reseek (soulseek).

sonarr, radarr, prowlarr, qbittorrent and reseek run inside a wireguard netns (`vpnNamespaces.wg` from `vpn-confinement`). sabnzbd stays in the main namespace, since usenet needs no vpn.

The arrs keep their state in the site's postgres. The host needs a db on its site (a host providing `db-server` or `db-ha-node`) and a media share (`lab.storage.mounts.media`). Evaluation fails with a clear message if either is missing.

```nix
{ modules, ... }: {
  imports = [modules.services.arr-stack.default];
  lab.storage.mounts.media.mountpoint = "/mnt/media";
  lab.arrStack.torrentingPort = 42924; # the port your vpn provider forwards
}
```

## options

- `torrentsPath`, `nzbPath` (default `<media mountpoint>/torrents` and `/nzb`): download dirs. The arr dbs store them, so moving them marks every item missing.
- `torrentingPort` (default `null`): qbittorrent's listen port, forwarded by the vpn provider. With `null`, qbittorrent picks its own port and no peer can connect in.
- `lanProxyPorts` (default `{sonarr=8989; radarr=7878; prowlarr=9696; qbittorrent=8888;}`): host ports DNAT'd into the netns. Only the site's edge hosts can reach them.
- `wgMtu` (default `1320`, tuned for AirVPN): applied after `wg setconf`, since VPN-Confinement drops the MTU.
- `sabnzbdHostWhitelist`: extra hostnames for sabnzbd's `host_whitelist`.
- `reseek.enable`, `reseek.soulseekPort`: the soulseek daemon and its forwarded port.

## gotchas

- VPN-Confinement caps namespace names at 7 chars (the name becomes the unit and interface suffix). This stack uses `wg`.
- The arrs reach the db outside the tunnel. The db address is in the netns `allowedEgress`, masqueraded to this host's address, which the db allow-lists.
- The arr db role is published as a `db-client` fact. The site's db host creates it.
- `services.prowlarr` takes no env file, so the prowlarr unit is defined here directly.
- qbittorrent's `ResumeDataStorageType` is pinned to `Legacy` (`.fastresume` on disk, easier to back up).
- recyclarr runs daily with a fixed quality-profile and custom-format policy in `_recyclarr.nix`. Change the policy there.
- qbittorrent state (BT_backup, RSS, GeoDB) lives under `<site dataDir>/qbittorrent` and isn't nix-managed.
- prowlarr's indexer config lives in postgres. Download clients and the jellyfin notification are reconciled from nix (`reconcile.sh`).
- The jellyfin rescan notification and its api key only work when jellyfin runs on the same host, because the netns reaches the host only over the veth bridge.
