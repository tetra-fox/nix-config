{
  config,
  hostBases,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.mesa-dns-02.modules = [
    {
      imports = [
        hostBases.dns-host
        nixos.site-mesa-dns
      ];

      lab.site = {
        hostOctet = 161;
        proxmoxParent = "bickle";
      };
    }
  ];
}
