{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.mesa-auth-01.modules = [
    ({
      config,
      lib,
      ...
    }: let
      inherit (config.lab.site) domain;
    in {
      imports = [
        nixos.server

        nixos.podman
        nixos.authentik
      ];

      lab = {
        site.hostIp = "192.168.10.120";
        site.internalIp = "10.10.0.120";

        authentik = {
          enable = true;

          # appliances, which have no nix module to publish from
          clients.oidc = {
            home-assistant = {
              title = "Home Assistant";
              clientId = "XLkh5uHjvLlZEJJix2j5J7uKPexY7asZc439Eu5A";
              clientSecret = "home_assistant/oidc/client_secret";
              redirectUris = [
                "https://home.${domain}/auth/openid/callback"
                # hass-openid sends the browser's origin, so HA opened by its LAN address needs its own entry
                "http://192.168.10.5:8123/auth/openid/callback"
              ];
              scopes = ["email" "entitlements"];
              openInNewTab = true;
              accessGroups = ["local_users"];
            };

            # the realm reads preferred_username and groups only
            proxmox-ve = {
              title = "Proxmox VE";
              clientId = "4GEjBmZiMxN9j6TTVKLne6KmRozYc08bPUzzkHSS";
              clientSecret = "proxmox/oidc/client_secret";
              redirectUris = map (node: "https://${node}.${domain}") (lib.attrNames config.lab.appliances.proxmoxNodes);
              # without it authentik opens the first redirect uri, which follows the nodes' name order
              launchUrl = "https://milkfish.${domain}";
              appGroup = "puting";
              accessGroups = ["pve_viewer" "sysadmin"];
            };
          };
        };
      };

      system.stateVersion = "26.11";
    })
  ];
}
