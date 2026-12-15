# the wireguard netns the arrs, qbittorrent and reseek run in. everything in it leaves through
# the tunnel, apart from the LAN addresses in allowedEgress
{netns}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  cfg = config.lab.arrStack;
  vpn = config.vpnNamespaces.${netns};

  wgConfTemplate = ''
    [Interface]
    PrivateKey = ${config.sops.placeholder."vpn/wireguard/private_key"}
    Address = ${config.sops.placeholder."vpn/wireguard/address"}
    DNS = 1.1.1.1

    [Peer]
    PublicKey = ${config.sops.placeholder."vpn/wireguard/peer_public_key"}
    PresharedKey = ${config.sops.placeholder."vpn/wireguard/preshared_key"}
    Endpoint = ${config.sops.placeholder."vpn/wireguard/peer_endpoint"}
    AllowedIPs = 0.0.0.0/0,::/0
    PersistentKeepalive = 15
  '';
in {
  vpnNamespaces.${netns} = {
    enable = true;
    wireguardConfigFile = config.sops.templates."wg.conf".path;
    # the edge hosts only, so LAN clients can't skip caddy's lan_only and forward_auth.
    # on-host helpers use the netns address and aren't affected
    allowedIngress = map (ip: "${ip}/32") (topo.provider "edge").ips;
    allowedEgress = [vpn.bridgeAddress];
    portMappings =
      lib.mapAttrsToList (_: port: {
        from = port;
        to = port;
        protocol = "tcp";
      })
      cfg.lanProxyPorts;
  };

  # VPN-Confinement drops MTU during wg-quick parsing, set it on the iface ourselves
  systemd.services.${netns}.serviceConfig.ExecStartPost = [
    "${pkgs.iproute2}/bin/ip -n ${netns} link set ${netns}0 mtu ${toString cfg.wgMtu}"
  ];

  sops.secrets = lib.genAttrs [
    "vpn/wireguard/private_key"
    "vpn/wireguard/peer_public_key"
    "vpn/wireguard/preshared_key"
    "vpn/wireguard/peer_endpoint"
    "vpn/wireguard/address"
  ] (_: {});

  sops.templates."wg.conf" = {
    content = wgConfTemplate;
    mode = "0400";
    # the netns units are bound to wg, so they cycle with it and never run without the tunnel
    restartUnits = ["${netns}.service"];
  };

  # bindsTo takes the arrs down with the netns unit: they end up stopped, not failed, so the
  # unit-failed baseline never sees it
  lab.monitoring.alerts = [
    {
      name = "arr vpn down";
      expr = ''systemd_unit_state{name="${netns}.service",state="active"} == bool 0'';
      summary = "vpn netns unit on {{ $labels.instance }} is not active, the arr stack is down with it";
      labels.severity = "critical";
    }
  ];
}
