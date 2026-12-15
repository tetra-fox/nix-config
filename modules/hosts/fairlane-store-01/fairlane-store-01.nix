{
  fleet,
  hostBases,
  ...
}: {
  easy-hosts.hosts.fairlane-store-01.modules = [
    {
      imports = [
        (import ./_storage.nix {inherit fleet;})

        hostBases.store-host
      ];

      lab = {
        site = {
          hostIp = "192.168.10.100";
          internalIp = "10.10.0.100";
          proxmoxParent = "pooltoy";
        };

        backup.restic = {
          bucket = "fairlane-12c7ab1b";
          # ext4, no snapshot, so restic reads the tree live. safe because HAOS uploads rename into
          # place. the media library is left out on purpose
          paths = ["/mnt/bigdisk/backup"];
        };
      };
    }
  ];
}
