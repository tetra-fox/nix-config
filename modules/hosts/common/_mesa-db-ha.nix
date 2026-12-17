# a mesa patroni member. identical on all three nodes, any one can be leader and must be able
# to bootstrap
{nixos}: {config, ...}: {
  imports = [
    nixos.server

    nixos.store-mount
    nixos.postgres
  ];

  # the dump unit orders on the mount itself
  lab.storage.mounts."backup/postgres".mountpoint = "/mnt/pgbackup";

  lab.postgres = {
    ha = {
      enable = true;
      vip = "${config.lab.net.internalPrefix}.115";
    };

    admin.enable = true;

    backup = {
      enable = true;
      dir = "/mnt/pgbackup";
    };

    extraAllowedCidrs = [config.lab.net.trustedCidr];
  };

  system.stateVersion = "26.11";
}
