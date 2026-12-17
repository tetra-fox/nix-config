# fleet

the cross-host lookup: which host in a site provides a capability, and at what address. no host names another. `_engine.nix` holds it and names no service and no site. `modules/platform/fleet/_topo.nix` gives it to every nixos host as the `topo` module argument.

## usage

```nix
# flake-parts level, once per capability
fleet.caps.auth-server.description = "the site's authentik server";

# on the host that runs it, gated on a plain input
lab.topology.provides = ["auth-server"];
lab.topology.publish.auth-server.port = 9000;

# on any host of the same site
auth = topo.provider "auth-server";
auth.hosts      # provider host names
auth.ip         # the one provider's address. null with none, throws with two
auth.ips        # every provider's address
auth.facts.port # a published fact every provider agrees on
auth.endpoint   # the published vip fact, else the lone provider's address
auth.url        # https://<host> of the provider's one route
topo.endpointOf ["db-server" "db-ha-node"]       # endpoint of the first capability that has a provider
topo.siteValues ["lab" "monitoring" "exporters"] # one option off every site host, as {host, ip, value}
```

a site is the hostname prefix: `mesa-db-01` and `mesa-svc-01` share site `mesa`. an address is `lab.site.internalIp` when set, else `lab.site.hostIp`.

a new capability is one `fleet.caps` declaration and one `provides` line in the module that serves it. a name missing from `fleet.caps` fails eval where it is provided or looked up. a new host joins its site by its hostname.

## invariant

everything read across hosts is a plain input: `lab.topology.{provides,publish,routes}` and `lab.site.{hostIp,internalIp}`. a value derived from a peer cycles at eval as soon as two hosts in a site read each other's. the engine cannot check a published fact or a `siteValues` path, so the module that sets one keeps the rule.

## files

| File | Description |
|---|---|
| `_engine.nix` | the lookup. depends on `lib` and `_site-prefix.nix` |
| `_site-prefix.nix` | the site of a hostname |
| `_fleet-test.nix` | a fictional fleet with capabilities the engine does not know, run by `just fleet-test` |
| `_allow-from.nix`, `_nfs-exports.nix`, `_nixd-settings.nix` | helpers exported through the `fleet` argument |
| `fleet.nix` | the flake-parts `fleet` module argument |

- when `_fleet-test.nix` needs an `_engine.nix` change to pass, the engine has stopped being generic
