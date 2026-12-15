{
  config,
  fleet,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  fleet.caps.radio.description = "the site's liquidsoap radio stream";

  easy-hosts.hosts.mesa-svc-03.modules = [
    {
      imports = [
        nixos.server

        nixos.store-mount
        nixos.podman

        (import ./_asf.nix {inherit fleet;})
        ./_bambuddy.nix
        ./_nowplaying.nix
        (import ./_radio.nix {inherit fleet;})
      ];

      lab.site = {
        hostIp = "192.168.10.132";
        internalIp = "10.10.0.132";
        proxmoxParent = "bickle";
      };

      system.stateVersion = "26.11";
    }
  ];
}
