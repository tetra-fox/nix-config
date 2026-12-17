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
      imports = with nixos; [
        (import ./_storage.nix {inherit fleet;})

        hostBases.store-host
        zfs

        samba
        avahi
        smartctl
      ];

      lab = {
        avahi.publish = true;

        site.hostOctet = 100;

        backup.restic = {
          bucket = "mesa-512e3904";
        };
      };
    }
  ];
}
