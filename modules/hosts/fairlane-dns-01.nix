{
  config,
  hostBases,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.fairlane-dns-01.modules = [
    {
      imports = [
        hostBases.dns-host
        nixos.site-fairlane-dns
      ];

      lab = {
        site = {
          hostIp = "192.168.10.160";
          internalIp = "10.10.0.160";
          proxmoxParent = "pooltoy";
        };

        # v6 heartbeat source
        bind.ha.hostV6 = "fd00:10::160";
      };
    }
  ];
}
