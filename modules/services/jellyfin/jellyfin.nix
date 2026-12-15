_: {
  fleet.caps.media.description = "the site's jellyfin";

  flake.modules.nixos.jellyfin = {
    config,
    lib,
    ...
  }: let
    inherit (config.lab.jellyfin) host;
    # upstream has no port option, 8096 is baked into its kestrel config
    port = 8096;
  in {
    imports = [./_ldap.nix];

    # TODO: drop with the topology wrappers
    options.lab.jellyfin.host = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "jellyfin.${config.lab.site.domain}";
    };

    config = {
      lab.topology = {
        provides = ["media"];
        # host for authentik's launch url, the ldap provider has none of its own
        publish.media = {inherit host port;};
        routes = [{inherit host port;}];
      };

      # pin the uid: NFS squashes on uid, not name
      users.users.jellyfin.uid = 991;

      # the gid every box sharing media files agrees on
      users.groups.${config.lab.media.group}.gid = config.lab.media.gid;

      services.jellyfin = {
        enable = true;
        group = lib.mkDefault config.lab.media.group;
        # clients come through caddy, the route opens 8096 to the edge hosts
        openFirewall = false;
        dataDir = "${config.lab.site.dataDir}/jellyfin/data";
        cacheDir = "${config.lab.site.dataDir}/jellyfin/cache";
        configDir = "${config.lab.site.dataDir}/jellyfin/config";
        logDir = "${config.lab.site.dataDir}/jellyfin/log";
      };
    };
  };
}
