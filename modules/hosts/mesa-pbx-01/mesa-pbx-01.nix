{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  fleet.caps.pbx.description = "the site's phone system";

  easy-hosts.hosts.mesa-pbx-01.modules = [
    {
      imports = [
        nixos.server
        ./_pbx.nix
      ];

      lab.site = {
        hostIp = "192.168.10.170";
        internalIp = "10.10.0.170";
        proxmoxParent = "bickle";
      };

      system.stateVersion = "26.11";
    }
  ];
}
