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
        hostIp = "192.168.10.161";
        internalIp = "10.10.0.161";
        proxmoxParent = "bickle";
      };
    }
  ];
}
