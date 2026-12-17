# caddy

the site edge. the Caddyfile is rendered from `lab.topology.routes`: every same-site host that declares a route gets a vhost proxying to it (the declaring host is the upstream, resolved by the fleet engine). blocks the engine can't derive (the root vhost, and appliances with no capability publisher such as home assistant and the proxmox nodes) go in `lab.caddy.staticTail`.

```nix
# nixos = config.flake.modules.nixos
{
  imports = [nixos.caddy];
  lab.caddy.staticTail = ''
    example.org {
    	import log
    	respond "hello"
    }
  '';
}
```

the acme issuer defaults to cloudflare DNS-01 (`lab.caddy.certIssuer`). the plugin is baked into `lab.caddy.package`, and `lab.caddy.environmentSecrets` maps the env var `CF_TOKEN` to its sops secret. a site on another dns provider overrides all three.

two fail2ban jails run against `/var/log/caddy/access.log`. loopback and all private ranges (RFC1918 and `fc00::/7`) are in `ignoreIP`.

- `caddy-status` (`files/caddy-status.conf`): bans IPs that hit 401/429 too often (5 in 10m, 1h base ban doubling up to 1 week). auth/rate abuse. 403 is left out because apps return it to signed-in users their role doesn't allow.
- `caddy-probe` (`files/caddy-probe.conf`): bans an IP on its first request (maxretry=1, 24h base) whose path matches a known vulnerability-scanner probe (`.php`, `/.env`, `/.git/`, wordpress paths, phpunit, shells). it matches the path at any status, so it also catches a probe that a real backend answered with 200 or 302. the `.php` catch-all is safe because nothing behind this caddy serves php.

## probe list

`caddy-probe.conf` is seeded from this fleet's access logs and extended by hand. to find new probe paths, ssh to the current edge VIP holder and rank the suspicious paths:

```sh
LOG=/var/log/caddy/access.log
# top request paths with app noise and the proxied services' own APIs stripped, most-hit first
grep -oE '"(GET|POST|HEAD|PUT) [^"]*"' "$LOG" \
  | sed -E 's/"[A-Z]+ ([^ ?]*)[^"]*"/\1/' \
  | grep -vE '^/(frontend_latest|api|hacsfiles|Items|Shows|Users|Sessions|Plugins|System|Library|Branding|socket|web/)' \
  | grep -vE '\.(js|css|map|png|jpe?g|svg|woff2?|ico|json|webp|gif)$' \
  | sort | uniq -c | sort -rn | head -50
```

the exclude list covers the services behind this caddy, such as home assistant's frontend and jellyfin's `/Items`, `/Shows` and `/Users`. a path left near the top that no service serves is a probe candidate. add the distinctive path fragment to `probe_paths`, escaping every literal dot. never add bare `/login`, `/admin`, `/api`, `/wp-json` (without the specific plugin) or anything a real service could serve.

## options (`lab.caddy.*`)

| Option | Default | Description |
|---|---|---|
| `certIssuer` | cloudflare DNS-01 | the Caddyfile global options block that sets the acme issuer, braces included |
| `package` | caddy with the cloudflare dns and transform-encoder plugins | the caddy build |
| `environmentSecrets` | `{CF_TOKEN = "caddy/cloudflare/token";}` | env var name -> sops secret name, rendered into caddy's EnvironmentFile |
| `staticTail` | `""` | host-specific Caddyfile blocks appended after the engine-rendered route vhosts |
| `ha.enable` | `false` | keepalived and the edge VIP on this host |
| `ha.vip` | `null` | the floating virtual IP keepalived parks on a live edge host |
| `ha.virtualRouterId` | `52` | VRRP router id for the edge VIP, unique per L2 segment |

- `ha.vip` sits on the server VLAN, and the router forwards 443 and 80 to it. every edge host declares the same value

## gotchas

- the cloudflare plugin is compiled into the package (`pkgs.caddy.withPlugins`). the `hash` pin has to change together with the version. run `just update-caddy-hash` instead of copying it out of a failed rebuild by hand
- both filters match apache-style common_log, which caddy's `transform-encoder` plugin writes
- `caddy-status` skips 404 and other 4xx, which a reverse-proxied SPA returns constantly for missing source maps and favicons. `caddy-probe` anchors its match to the request path and stops at `?`, so a probe path reflected into a real `/login?redirectTo=...` query does not trip it
- engine-rendered vhosts import the `(log)` snippet. a `staticTail` vhost has to import it too, or its requests never reach `/var/log/caddy/access.log` and neither jail sees them
