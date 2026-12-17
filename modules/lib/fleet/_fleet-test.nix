# a fictional non-mesa fleet. if this ever needs an _engine.nix change to pass, the engine
# stopped being generic. run with `just fleet-test`
{lib}: let
  engine = import ./_engine.nix {inherit lib;};
  sitePrefix = import ./_site-prefix.nix;

  cfgs = {
    acme-cache-01 = {
      config = {
        networking.hostName = "acme-cache-01";
        lab = {
          site.hostIp = "10.0.0.1";
          site.internalIp = "10.1.0.1";
          topology = {
            provides = ["cache-node" "metrics" "queue" "lb"];
            publish = {
              cache-node = {
                port = 9000;
                vip = "10.1.0.100";
              };
              queue = {
                port = 5672;
                region = "eu";
              };
              # differs from cache-02's, for the divergent vip test
              lb.vip = "10.1.0.200";
            };
            routes = [
              {
                host = "cache1.acme.example";
                port = 9000;
              }
            ];
          };
        };
      };
    };
    acme-cache-02 = {
      config = {
        networking.hostName = "acme-cache-02";
        lab = {
          site.hostIp = "10.0.0.2";
          topology = {
            provides = ["cache-node" "queue" "lb"];
            publish = {
              cache-node = {
                port = 9000;
                vip = "10.1.0.100";
              };
              # the port differs from cache-01's, for the facts disagreement test
              queue = {
                port = 5673;
                region = "eu";
              };
              lb.vip = "10.1.0.201";
            };
          };
        };
      };
    };
    acme-web-01 = {
      config = {
        networking.hostName = "acme-web-01";
        lab = {
          site.hostIp = "10.0.0.3";
          topology.provides = ["web"];
          # two routes: a multi-route provider for the publicUrlProviding throw test
          topology.routes = [
            {
              host = "web.acme.example";
              port = 80;
            }
            {
              host = "admin.acme.example";
              port = 8080;
            }
          ];
        };
      };
    };
    beta-cache-01 = {
      config = {
        networking.hostName = "beta-cache-01";
        lab = {
          site.hostIp = "10.9.9.1";
          topology.provides = ["cache-node"];
          # a route in another site, to prove routesInSite excludes it
          topology.routes = [
            {
              host = "cache.beta.example";
              port = 9000;
            }
          ];
        };
      };
    };
  };

  f = engine {
    nixosConfigurations = cfgs;
    hostName = "acme-web-01";
    caps = lib.genAttrs ["cache-node" "metrics" "queue" "lb" "web" "nonexistent"] (_: {});
  };

  checks = [
    {
      name = "site scoping excludes other sites";
      ok = (f.provider "cache-node").hosts == ["acme-cache-01" "acme-cache-02"];
    }
    # cache-01 has both ips, cache-02 only hostIp
    {
      name = "provider ips prefer internalIp, fall back to hostIp";
      ok = (f.provider "cache-node").ips == ["10.1.0.1" "10.0.0.2"];
    }
    {
      name = "single-provider capability resolves";
      ok = (f.provider "metrics").ip == "10.1.0.1";
    }
    {
      name = "provider ip throws when two hosts claim a single-provider cap";
      ok = !(builtins.tryEval (f.provider "cache-node").ip).success;
    }
    {
      name = "routesInSite resolves upstreams and scopes to site";
      ok = let
        # sort by host so this tests route membership, not the incidental attrNames fold order
        got = lib.sort (a: b: a.host < b.host) (map (r: {inherit (r) host upstream;}) f.routesInSite);
      in
        got
        == [
          {
            host = "admin.acme.example";
            upstream = "10.0.0.3:8080";
          }
          {
            host = "cache1.acme.example";
            upstream = "10.1.0.1:9000";
          }
          {
            host = "web.acme.example";
            upstream = "10.0.0.3:80";
          }
        ];
    }
    {
      name = "provider url is the single provider's route url";
      ok = (f.provider "metrics").url == "https://cache1.acme.example";
    }
    {
      name = "provider url throws on multiple providers";
      ok = !(builtins.tryEval (f.provider "cache-node").url).success;
    }
    {
      name = "provider url throws when the provider has multiple routes";
      ok = !(builtins.tryEval (f.provider "web").url).success;
    }
    {
      name = "provider resolves hosts, ips and the published facts every provider agrees on";
      ok = let
        p = f.provider "cache-node";
      in
        p.hosts
        == ["acme-cache-01" "acme-cache-02"]
        && p.ips == ["10.1.0.1" "10.0.0.2"]
        && p.facts
        == {
          port = 9000;
          vip = "10.1.0.100";
        };
    }
    {
      name = "provider endpoint is the published vip";
      ok = (f.provider "cache-node").endpoint == "10.1.0.100";
    }
    {
      name = "provider endpoint is the lone provider's ip without a vip, and its facts are empty";
      ok = let
        p = f.provider "metrics";
      in
        p.endpoint == "10.1.0.1" && p.facts == {} && p.url == "https://cache1.acme.example";
    }
    {
      name = "provider of an absent capability has no hosts, facts, endpoint or url";
      ok = let
        p = f.provider "nonexistent";
      in
        p.hosts == [] && p.ips == [] && p.ip == null && p.facts == null && p.endpoint == null && p.url == null;
    }
    {
      name = "provider each keeps facts that differ per provider, with both addresses";
      ok =
        map (e: {inherit (e) host ip hostIp internalIp facts;}) (f.provider "queue").each
        == [
          {
            host = "acme-cache-01";
            ip = "10.1.0.1";
            hostIp = "10.0.0.1";
            internalIp = "10.1.0.1";
            facts = {
              port = 5672;
              region = "eu";
            };
          }
          {
            host = "acme-cache-02";
            ip = "10.0.0.2";
            hostIp = "10.0.0.2";
            internalIp = null;
            facts = {
              port = 5673;
              region = "eu";
            };
          }
        ];
    }
    {
      name = "a fact providers disagree on throws when read, the agreed ones still resolve";
      ok = let
        p = f.provider "queue";
      in
        p.facts ? port && !(builtins.tryEval p.facts.port).success && p.facts.region == "eu";
    }
    {
      name = "divergent published vips throw at the endpoint";
      ok = !(builtins.tryEval (f.provider "lb").endpoint).success;
    }
    {
      name = "provider throws on a capability outside the registry";
      ok = !(builtins.tryEval (f.provider "typo")).success;
    }
    {
      name = "endpointOf takes the first capability with a provider";
      ok =
        f.endpointOf ["metrics" "cache-node"]
        == "10.1.0.1"
        && f.endpointOf ["nonexistent" "cache-node"] == "10.1.0.100"
        && f.endpointOf ["nonexistent"] == null;
    }
    {
      name = "siteValues reads one option off every site host";
      ok =
        f.siteValues ["lab" "site" "hostIp"]
        == [
          {
            host = "acme-cache-01";
            ip = "10.1.0.1";
            value = "10.0.0.1";
          }
          {
            host = "acme-cache-02";
            ip = "10.0.0.2";
            value = "10.0.0.2";
          }
          {
            host = "acme-web-01";
            ip = "10.0.0.3";
            value = "10.0.0.3";
          }
        ];
    }
    # a name that doesn't parse comes back whole, which hosts/common reads as a host outside any site
    {
      name = "sitePrefix parses the site off a hostname";
      ok =
        map sitePrefix [
          "mesa-db-01"
          "mesa-db-1"
          "hara"
          "mesa-db-01-old"
          "mesa-db-alt-01"
          "mesa-DB-01"
        ]
        == [
          "mesa"
          "mesa"
          "hara"
          "mesa-db-01-old"
          "mesa"
          "mesa-DB-01"
        ];
    }
  ];

  failures = lib.filter (c: !c.ok) checks;
in
  if failures == []
  then "ok"
  else throw "fleet-test failed: ${lib.concatMapStringsSep ", " (c: c.name) failures}"
