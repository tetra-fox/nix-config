{
  config,
  hostBases,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.fairlane-dns-02.modules = [
    {
      imports = [
        hostBases.dns-host
        nixos.site-fairlane-dns
      ];

      lab = {
        site = {
          hostOctet = 161;
          proxmoxParent = "plush";
        };

        bind.ha.hostV6 = "fd00:10::161";
      };
    }
  ];
}
