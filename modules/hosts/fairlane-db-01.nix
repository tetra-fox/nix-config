{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  # single postgres node on purpose, 2 proxmox nodes can't quorum a db
  easy-hosts.hosts.fairlane-db-01.modules = [
    ({config, ...}: {
      imports = with nixos; [
        server

        postgres
      ];

      lab = {
        site = {
          hostOctet = 110;
          proxmoxParent = "pooltoy";
        };

        postgres = {
          server.enable = true;
          admin.enable = true;
          # local dumps only, this host has no restic: covers a bad migration, not the disk dying
          backup.enable = true;
          extraAllowedCidrs = [config.lab.net.trustedCidr];
        };
      };

      system.stateVersion = "26.11";
    })
  ];
}
