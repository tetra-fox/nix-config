_: {
  fleet.caps.media.description = "the site's jellyfin";

  flake.modules.nixos.jellyfin = {
    config,
    lib,
    ...
  }: let
    host = "jellyfin.${config.lab.site.domain}";
    # upstream has no port option, 8096 is baked into its kestrel config
    port = 8096;
  in {
    imports = [./_codecs.nix ./_ldap.nix ./_transcoder.nix];

    config = {
      lab.topology = {
        provides = ["media" "auth-client"];
        publish = {
          media = {inherit host port;};
          # the search filter is in _ldap.nix. not gated on the site having an outpost: that
          # reads every host's provides, this one's included, and cycles
          auth-client.ldap.jellyfin = {
            title = "Jellyfin";
            appGroup = "Media";
            # the ldap provider has no url of its own to guess
            launchUrl = "https://${host}";
            accessGroups = ["jellyfin_users"];
          };
        };
        routes = [{inherit host port;}];
      };

      # NFS keeps the numeric owner, so the uid has to match on every box that writes the share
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

        # the nix settings are the source of truth, a ui edit is backed up and replaced on restart.
        # enabled with type "none" on a host without a gpu: nixpkgs leaves encoding.xml alone
        # otherwise, and a removed transcoder's settings would stay in it
        forceEncodingConfig = true;
        hardwareAcceleration = {
          enable = true;
          device = lib.mkDefault "/dev/null";
        };
      };
    };
  };
}
