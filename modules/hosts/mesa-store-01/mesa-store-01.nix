{
  config,
  fleet,
  hostBases,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.mesa-store-01.modules = [
    {
      imports = [
        (import ./_storage.nix {inherit fleet;})

        hostBases.store-host
        nixos.zfs

        nixos.samba
        nixos.avahi
        nixos.smartctl
      ];

      lab = {
        avahi.publish = true;

        site.hostIp = "192.168.10.100";
        site.internalIp = "10.10.0.100";

        backup.restic = {
          bucket = "mesa-512e3904";
        };
      };
    }
  ];
}
