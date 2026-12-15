# mesa's clients from before they published their own. each moves out: a nix-managed service
# publishes it under auth-client from its own module, an appliance goes to the auth host's
# lab.authentik.clients
# TODO: delete once every entry has moved
{
  domain,
  proxmoxNodes,
}: {
  oidc = {
    # role from entitlements (hosts/mesa-mon-01). open to every user, the role mapping makes
    # anyone outside superadmin and sysadmin a Viewer
    grafana = {
      title = "Grafana";
      clientId = "Wn5qil44lN5vTsbO7qDzpjl34ZB0oK2tzD3UrOaE";
      clientSecret = "grafana/oidc/client_secret";
      redirectUris = ["https://stats.${domain}/login/generic_oauth"];
      logout = {
        uri = "https://stats.${domain}/logout";
        method = "frontchannel";
      };
      scopes = ["email" "entitlements"];
      appGroup = "puting";
      anyUser = true;
      entitlements = {
        GrafanaAdmin = ["superadmin"];
        Admin = ["sysadmin"];
      };
    };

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
      redirectUris = map (node: "https://${node}.${domain}") proxmoxNodes;
      # without it authentik opens the first redirect uri, which follows the nodes' name order
      launchUrl = "https://milkfish.${domain}";
      appGroup = "puting";
      accessGroups = ["pve_viewer" "sysadmin"];
    };

    # roles from bambuddy's group mapping (hosts/mesa-svc-03/bambuddy.nix)
    bambuddy = {
      title = "Bambuddy";
      clientId = "bambuddy";
      clientSecret = "bambuddy/oidc/client_secret";
      redirectUris = ["https://bb.${domain}/api/v1/auth/oidc/callback"];
      launchUrl = "https://bb.${domain}";
      accessGroups = ["sysadmin" "printer_admin" "local_users"];
    };
  };
}
