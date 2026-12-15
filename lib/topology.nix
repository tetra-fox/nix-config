# the named derives consumers used before topo.provider, kept as wrappers over it so nothing
# moves at once. each reads a provider's internals or names a service, which topo.provider and
# published facts replace
# TODO: delete each derive once its last consumer reads topo.provider instead
{lib}: args: let
  engine = import ./engine.nix {inherit lib;} args;
  inherit (engine) provider hostsInSite haEndpointFor optionalHaEndpointFor;

  # none -> `absent`, several -> error. `read` must return an input or a static-defaulted
  # readOnly option, never a peer-derived value
  inputOfProviding = cap: read: absent: let
    inherit (provider cap) hosts;
  in
    if hosts == []
    then absent
    else if lib.length hosts == 1
    then read args.nixosConfigurations.${builtins.head hosts}.config
    else throw "fleet: site '${engine.mySite}' has ${toString (lib.length hosts)} hosts providing '${cap}'; expected at most one";
in
  engine
  // {
    # hostIp, not ipOf's internal-VLAN pick: direct ssh/smb/nfs clients are on the server VLAN.
    # without these, host names fall through to the zone's wildcard-to-edge record
    hostRecords =
      lib.concatMapStrings
      (name: let
        hostIp = args.nixosConfigurations.${name}.config.lab.site.hostIp or null;
      in
        lib.optionalString (hostIp != null) "${name} IN A ${hostIp}\n")
      hostsInSite;

    serverIp = (provider "monitoring").ip;
    # consumers assert exactly one
    siteServers = (provider "monitoring").hosts;
    authServerIp = (provider "auth-server").ip;
    mediaHostIp = (provider "media").ip;
    storageHostIp = (provider "storage").ip;
    immichHostIp = (provider "immich").ip;
    radioHostIp = (provider "radio").ip;
    pbxHostIp = (provider "pbx").ip;

    # for immich's oauth issuerUrl. safe because it never feeds authentik's own config
    authServerUrl = (provider "auth-server").url;

    # the vipPaths read the providers' own options. a published `vip` fact replaces them
    dbEndpointIp = optionalHaEndpointFor {
      singleCap = "db-server";
      haCap = "db-ha-node";
      vipPath = ["lab" "postgres" "ha" "vip"];
    };
    edgeEndpointIp = haEndpointFor {
      cap = "edge";
      vipPath = ["lab" "caddy" "ha" "vip"];
    };
    # clients get the resolver from DHCP, the consumer is blackbox's dns probe
    dnsEndpointIp = haEndpointFor {
      cap = "dns";
      vipPath = ["lab" "bind" "ha" "vip"];
    };

    # netns clients are SNAT'd to their hostIp (lab.arrStack.netnsSnatHosts)
    dbClientCidrs = map (ip: "${ip}/32") (provider "db-client").ips;
    # caddy proxies from its own box IP, not the VIP
    edgeHostIps = (provider "edge").ips;

    # every host that can run the dump: the single server, or any patroni member since each can lead
    dbNodeIps = (provider "db-server").ips ++ (provider "db-ha-node").ips;

    # cycle-safe: readOnly, defaulted from static attrsets
    arrDbRole = inputOfProviding "arr" (c: c.lab.arrStack.dbRole) null;

    # the store box owns immich's dataset dirs with this uid, NFS writes are unsquashed
    immichUid = inputOfProviding "immich" (c: c.lab.immich.uid) null;

    # for caddy's forward-auth upstream
    authServerPort = inputOfProviding "auth-server" (c: c.lab.authentik.port) null;

    # for the authentik app's launch url
    mediaHost = inputOfProviding "media" (c: c.lab.jellyfin.host) null;

    # for ldap clients (jellyfin). the outpost publishes on the internal VLAN, which ipOf picks
    authLdap = let
      inherit (provider "auth-ldap") ip;
    in
      inputOfProviding "auth-ldap" (c: {
        inherit ip;
        port = c.lab.authentik.ldapPort;
        baseDn = c.lab.authentik.ldapBaseDn;
        bindUser = c.lab.authentik.ldapBindUser;
      })
      null;
  }
