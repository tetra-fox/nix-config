# NFS mounts of the site store host's shares. the store exports its pool root as the v4 root,
# so a share is mounted by name, `store:/media`
{
  flake.modules.nixos.store-mount = {
    config,
    lib,
    topo,
    ...
  }: {
    # a store reboot must not wedge boot here
    fileSystems =
      lib.mapAttrs' (share: m:
        lib.nameValuePair m.mountpoint {
          device = "${(topo.provider "storage").ip}:/${share}";
          fsType = "nfs";
          options = [
            "nfsvers=4.2"
            "nofail"
            "x-systemd.automount"
            "x-systemd.idle-timeout=600"
            "_netdev"
          ];
        })
      config.lab.storage.mounts;

    systemd.services = lib.mkMerge (lib.mapAttrsToList (_: m:
        lib.genAttrs m.gatedServices
        (_: {unitConfig.RequiresMountsFor = [m.mountpoint];}))
      config.lab.storage.mounts);
  };
}
