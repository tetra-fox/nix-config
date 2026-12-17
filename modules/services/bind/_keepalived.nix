{
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  cfg = config.lab.bind;
  inherit (cfg) ha;

  # the resolvers in the vip's cluster. topo's address is the internal VLAN's, the heartbeat path
  peers = lib.filter (p: p.facts ? vip) (topo.provider "dns").each;

  selfInternalIp = config.lab.site.internalIp;
  allDnsInternalIps = lib.sort lib.lessThan (map (p: p.ip) peers);
  otherDnsInternalIps = lib.filter (ip: ip != selfInternalIp) allDnsInternalIps;
  selfIdx = lib.lists.findFirstIndex (ip: ip == selfInternalIp) null allDnsInternalIps;

  # empty unless the site is dual-stack (ha.hostV6 set)
  otherDnsV6 = map (p: p.facts.hostV6) (lib.filter (p: p.facts ? hostV6 && p.facts.hostV6 != ha.hostV6) peers);
in {
  config = lib.mkIf (cfg.enable && ha.enable) {
    lab.topology.publish.dns =
      {inherit (ha) vip;}
      // lib.optionalAttrs (ha.hostV6 != null) {inherit (ha) hostV6;};

    assertions = [
      {
        assertion = selfInternalIp != null;
        message = "lab.bind.ha.enable requires lab.site.internalIp (the v4 VRRP heartbeat rides the internal VLAN)";
      }
    ];

    # v6 heartbeat source, and the address the v6 VIP sits next to
    networking.interfaces.${config.lab.site.serverInterface}.ipv6.addresses = lib.mkIf (ha.hostV6 != null) [
      {
        address = ha.hostV6;
        prefixLength = 64;
      }
    ];

    lab.vrrp = {
      enable = true;
      inherit (ha) vip;
      vrrpInterface = config.lab.site.internalInterface; # heartbeat on the isolated VLAN
      vipInterface = config.lab.site.serverInterface; # but the VIP is client-facing, on the server VLAN
      inherit (ha) virtualRouterId;
      priorityIndex = selfIdx;
      unicastSrcIp = selfInternalIp;
      unicastPeers = otherDnsInternalIps;
      instanceName = "bindvip";

      # keepalived can't mix families in one instance, so v6 runs as a second one
      inherit (ha) vip6;
      virtualRouterId6 =
        if ha.vip6 != null
        then ha.virtualRouterId6
        else null;
      unicastSrcIp6 = ha.hostV6;
      unicastPeers6 = otherDnsV6;

      healthCheck = {
        name = "chk_bind";
        # authoritative zone, no recursion, so an upstream blip can't fail it
        script = ''${pkgs.dnsutils}/bin/dig +short +tries=1 +time=2 @127.0.0.1 ${config.lab.site.domain} A'';
      };
    };
  };
}
