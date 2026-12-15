# the named derives consumers used before topo.provider, kept as wrappers over the engine so
# nothing moves at once
{lib}: args: let
  engine = import ./_engine.nix {inherit lib;} args;
  inherit (engine) provider;
in
  engine
  // {
    # TODO: delete each derive below once its last consumer reads topo.provider instead

    dbEndpointIp = engine.endpointOf ["db-server" "db-ha-node"];

    # hostIp, not ipOf's internal-VLAN pick: direct ssh/smb/nfs clients are on the server VLAN.
    # without these, host names fall through to the zone's wildcard-to-edge record
    hostRecords =
      lib.concatMapStrings (h: lib.optionalString (h.value != null) "${h.host} IN A ${h.value}\n")
      (engine.siteValues ["lab" "site" "hostIp"]);

    mediaHostIp = (provider "media").ip;
    immichHostIp = (provider "immich").ip;
    radioHostIp = (provider "radio").ip;
    pbxHostIp = (provider "pbx").ip;

    # for immich's oauth issuerUrl. safe because it never feeds authentik's own config
    authServerUrl = (provider "auth-server").url;

    edgeEndpointIp = (provider "edge").endpoint;

    # caddy proxies from its own box IP, not the VIP
    edgeHostIps = (provider "edge").ips;

    # every host that can run the dump: the single server, or any patroni member since each can lead
    dbNodeIps = (provider "db-server").ips ++ (provider "db-ha-node").ips;

    # the store box owns immich's dataset dirs with this uid, NFS writes are unsquashed
    immichUid = (provider "immich").facts.uid or null;
  }
