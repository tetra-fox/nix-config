# see README.md. everything read across hosts must be a plain input, never peer-derived, or two
# hosts deriving from each other eval-cycle. every published fact and every siteValues path
# must keep the same rule
{lib}: {
  # any {<name> = {config = ...};} attrset
  nixosConfigurations,
  hostName,
  # the capability registry, name -> declaration
  caps,
}: let
  sitePrefix = import ./_site-prefix.nix;

  mySite = sitePrefix hostName;

  isNixosHost = name: (nixosConfigurations.${name}.config.networking.hostName or null) != null;

  hostsInSite =
    lib.filter
    (name: isNixosHost name && sitePrefix nixosConfigurations.${name}.config.networking.hostName == mySite)
    (builtins.attrNames nixosConfigurations);

  # prefer internalIp so east-west traffic stays on the isolated VLAN. reads lab.site.* instead
  # of interfaces, which are ambiguous with two NICs
  ipOf = name: let
    site = nixosConfigurations.${name}.config.lab.site or {};
  in
    if (site.internalIp or null) != null
    then site.internalIp
    else (site.hostIp or null);

  hostsProviding = cap: lib.filter (name: lib.elem cap (nixosConfigurations.${name}.config.lab.topology.provides or [])) hostsInSite;

  # throws on >1 instead of returning null, or a consumer guarding on null silently skips the service
  ipProviding = cap: let
    hosts = hostsProviding cap;
  in
    if lib.length hosts == 0
    then null
    else if lib.length hosts == 1
    then ipOf (builtins.head hosts)
    else throw "fleet: site '${mySite}' has ${toString (lib.length hosts)} hosts providing '${cap}' (${lib.concatStringsSep ", " hosts}); expected at most one";

  ipsProviding = cap: lib.filter (ip: ip != null) (map ipOf (hostsProviding cap));

  # the declaring host is the upstream, so no route names an address
  routesInSite =
    lib.concatMap
    (name: let
      ip = ipOf name;
      routes = nixosConfigurations.${name}.config.lab.topology.routes or [];
    in
      if routes != [] && ip == null
      then throw "fleet: host '${name}' declares caddy routes but has no resolvable address (neither lab.site.internalIp nor hostIp is set)"
      else map (r: r // {upstream = "${ip}:${toString r.port}";}) routes)
    hostsInSite;

  # for a peer's url only, a service's own url derives from lab.site.domain. the result must not
  # feed config that reading routes forces. ambiguity throws, a null would drop config silently
  publicUrlProviding = cap: let
    hosts = hostsProviding cap;
  in
    if lib.length hosts == 0
    then null
    else if lib.length hosts > 1
    then throw "fleet: site '${mySite}' has ${toString (lib.length hosts)} hosts providing '${cap}'; publicUrlProviding expects exactly one"
    else let
      host = builtins.head hosts;
      routes = nixosConfigurations.${host}.config.lab.topology.routes or [];
    in
      if lib.length routes == 0
      then null
      else if lib.length routes == 1
      then "https://${(builtins.head routes).host}"
      else throw "fleet: '${cap}' provider '${host}' declares ${toString (lib.length routes)} routes; publicUrlProviding needs exactly one to name a public url";

  # the one non-null value among `values`, null when there is none
  agreed = values: what: let
    distinct = lib.unique (lib.filter (v: v != null) values);
  in
    if lib.length distinct > 1
    then throw "fleet: site '${mySite}' has ${toString (lib.length distinct)} distinct ${what}; every provider must publish the same"
    else if distinct != []
    then builtins.head distinct
    else null;

  published = cap: name: nixosConfigurations.${name}.config.lab.topology.publish.${cap} or {};

  # everything a consumer needs about a capability in its own site.
  # - facts: what providers publish under lab.topology.publish.<cap>, one value per key. a key
  #   is shared when every provider publishing it agrees, and throws when read if they differ.
  #   a per-host fact (a heartbeat source, a host's own v6) is read from `each` instead
  # - each: one entry per provider with its own facts and addresses. ip prefers the internal
  #   VLAN like ipOf, hostIp and internalIp are the raw lab.site values
  # - endpoint: the agreed `vip` fact when providers publish one, else the lone provider's ip
  provider = cap:
    if !(caps ? ${cap})
    then throw "fleet: unknown capability '${cap}', declare it in fleet.caps"
    else let
      hosts = hostsProviding cap;
      sets = map (published cap) hosts;
      keys = lib.unique (lib.concatMap lib.attrNames sets);
      facts = lib.genAttrs keys (key: agreed (map (s: s.${key} or null) sets) "'${key}' facts for '${cap}' among ${lib.concatStringsSep ", " hosts}");
    in {
      inherit hosts;
      ips = ipsProviding cap;
      ip = ipProviding cap;
      # null with no provider
      facts =
        if hosts == []
        then null
        else facts;
      each =
        map (name: let
          site = nixosConfigurations.${name}.config.lab.site or {};
        in {
          host = name;
          ip = ipOf name;
          hostIp = site.hostIp or null;
          internalIp = site.internalIp or null;
          facts = published cap name;
        })
        hosts;
      endpoint =
        if (facts.vip or null) != null
        then facts.vip
        else ipProviding cap;
      url = publicUrlProviding cap;
    };

  # the endpoint of the first capability in `caps` that has a provider, null when none has one.
  # for a service that is either one plain server or an HA cluster behind a vip
  endpointOf = caps: let
    present = lib.filter (cap: (provider cap).hosts != []) caps;
  in
    if present == []
    then null
    else (provider (builtins.head present)).endpoint;

  # every site host's value of an option at `path`, as {host, ip, value}. the option has to be
  # one every host declares (the contract's), and its value a plain input like everything else
  siteValues = path:
    map (name: {
      host = name;
      ip = ipOf name;
      value = lib.getAttrFromPath path nixosConfigurations.${name}.config;
    })
    hostsInSite;
in {
  inherit mySite hostsInSite ipOf routesInSite;
  inherit provider endpointOf siteValues;
  multiHost = lib.length hostsInSite > 1;
  myIp = ipOf hostName;
}
