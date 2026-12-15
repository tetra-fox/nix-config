{config, ...}: let
  inherit (config.flake.modules) nixos;
  domain = "fairlane.tetra.cool";
in {
  fleet.siteDomains.fairlane = domain;

  flake.modules.nixos = {
    # same address layout as mesa, see site-mesa. two proxmox nodes, so each host sets
    # lab.site.proxmoxParent
    site-fairlane = {
      imports = [../_common.nix];

      config.lab = {
        site = {
          inherit domain;
          internalCidr = "10.10.0.0/24";
          dataDir = "/var/lib/fairlane";
        };

        appliances = {
          # inter-VM traffic (nfs backups, the home. vhost) uses HAOS's internal-VLAN leg
          haosIp = "10.10.0.20";
          proxmoxNodes = {
            plush = "192.168.10.212";
            pooltoy = "192.168.10.7";
          };
        };
      };
    };

    site-fairlane-dns = {
      imports = [nixos.bind ../_dns-common.nix];

      lab.bind = {
        # real dual-stack WAN. -4 would refuse every v6 socket, the v6 VIP included
        dualStack = true;

        # the default trustedRanges is v4-only, so v6 clients would get REFUSED
        extraTrustedRanges = [
          "fd00::/8" # LAN ULAs (the resolver VIP + v6 clients)
          "fe80::/10" # v6 link-local
        ];

        # the v4 vip is in modules/hosts/common/_dns-host.nix
        ha.vip6 = "fd00:10::53";
      };
    };
  };
}
