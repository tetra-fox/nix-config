{config, ...}: let
  inherit (config.flake.modules) nixos;
  domain = "fairlane.tetra.cool";
  siteId = 2;
in {
  fleet.siteDomains.fairlane = domain;
  fleet.siteIds.fairlane = siteId;

  flake.modules.nixos = {
    # two proxmox nodes, so each host sets lab.site.proxmoxParent
    site-fairlane = {config, ...}: {
      imports = [./_common.nix];

      config.lab = {
        net = {inherit siteId;};

        site = {
          inherit domain;
          dataDir = "/var/lib/fairlane";
        };

        appliances = {
          # inter-VM traffic (nfs backups, the home. vhost) uses HAOS's internal-VLAN leg
          haosIp = "${config.lab.net.internalPrefix}.20";
          haosNodeExporterPort = 9100;
          proxmoxNodes = {
            plush = "${config.lab.net.serverPrefix}.8";
            pooltoy = "${config.lab.net.serverPrefix}.7";
          };
        };
      };
    };

    site-fairlane-dns = {
      imports = [nixos.bind ./_dns-common.nix];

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
