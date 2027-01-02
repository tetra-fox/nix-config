{config, ...}: let
  inherit (config.flake.modules) nixos;
  domain = "mesa.tetra.cool";
  siteId = 1;
in {
  fleet.siteDomains.mesa = domain;
  fleet.siteIds.mesa = siteId;

  flake.modules.nixos = {
    site-mesa = {
      config,
      lib,
      ...
    }: {
      imports = [./_common.nix];

      config.lab = {
        net = {inherit siteId;};

        site = {
          inherit domain;
          dataDir = "/var/lib/mesa";
          # hosts on bickle set it themselves. two of the three db nodes stay on milkfish, so losing
          # bickle keeps etcd quorum while the apps are still up
          proxmoxParent = lib.mkDefault "milkfish";
        };

        appliances = {
          # inter-VM traffic uses HAOS's internal-VLAN leg only, the server VLAN is for inter-VLAN routing
          haosIp = "${config.lab.net.internalPrefix}.20";
          haosNodeExporterPort = 9100;
          proxmoxNodes = {
            milkfish = "${config.lab.net.serverPrefix}.2";
            bickle = "${config.lab.net.serverPrefix}.3";
          };
        };
      };
    };

    site-mesa-dns = {config, ...}: {
      imports = [nixos.bind ./_dns-common.nix];

      # the UDM's web ui, the one appliance name that must resolve off the wildcard
      lab.bind.zone.extraRecords = "unifi IN A ${config.lab.net.gateway}";
    };
  };
}
