{nixos}: {config, ...}: {
  imports = [
    nixos.server

    nixos.jellyfin
    nixos.store-mount
    nixos.podman
    nixos.arr-stack
  ];

  lab = {
    storage.mounts.media.gatedServices = [
      "sonarr"
      "radarr"
      "jellyfin"
      "qbittorrent"
      "sabnzbd"
    ];

    podman.autoUpdate.enable = true;

    # so service uids can co-write
    site.dataDirGroup = config.lab.media.group;
  };

  users.users.${config.lab.user}.extraGroups = [config.lab.media.group];

  # paws off!
  system.stateVersion = "26.05";
}
