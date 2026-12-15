{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.mesa-svc-02.modules = [
    {
      imports = [
        nixos.server

        nixos.store-mount
        nixos.immich
      ];

      lab = {
        site.hostIp = "192.168.10.131";
        site.internalIp = "10.10.0.131";

        storage.mounts.immich = {
          mountpoint = "/mnt/immich";
          gatedServices = ["immich-server"];
        };

        # not a secret
        immich.oauth.clientId = "6Yn7cayRUwkkNHXKOWFHpMIjE7dr3RpAIsYLMsK4";
      };

      system.stateVersion = "26.11";
    }
  ];
}
