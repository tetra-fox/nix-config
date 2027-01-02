# / is wiped on every boot, only the paths in environment.persistence.main come back from the
# persistent volume. a module lists its own state next to the service that writes it. the
# volume and the ephemeral root come from the disk layout (disko-proxmox-vm). every server has
# it through the server profile, importing it is what turns it on
{
  flake.modules.nixos.impermanence = {
    config,
    pkgs,
    ...
  }: let
    cfg = config.environment.persistence.main;
  in {
    config = {
      environment.persistence.main = {
        enable = true;
        hideMounts = true;
        # its one warning wants /var/lib/nixos persisted for stable ids. userborn's files
        # are on the volume instead, see passwordFilesLocation below
        enableWarnings = false;

        directories = [
          "/var/log"
          # timer stamps, random seed, the timesync clock
          "/var/lib/systemd"
          "/var/lib/userborn"
          # every DynamicUser unit's state
          {
            directory = "/var/lib/private";
            mode = "0700";
          }
          # so large temporary files land on disk and not in the root tmpfs
          {
            directory = "/var/tmp";
            mode = "1777";
          }
        ];
        files = ["/etc/machine-id"];
      };

      # used in place on the volume instead of bound into /etc: userborn replaces passwd by
      # rename, which a bind mount blocks
      services.userborn.passwordFilesLocation = "${cfg.persistentStoragePath}/etc";

      # userborn bind mounts these from the volume and also lists an empty placeholder for each
      # as the mount target. every activation rewrites the placeholder, and renaming onto a
      # mount point fails. systemd creates a missing target, so none is needed
      # TODO: drop once nixpkgs' userborn module only adds them for an immutable /etc
      environment.etc = {
        subuid.enable = false;
        subgid.enable = false;
      };

      # impermanence chowns a directory it has to create by user name, in an activation
      # script that runs before /etc/passwd points at the volume. ordered after `etc` the
      # name resolves on every boot except the first one of a fresh install
      # TODO: drop once impermanence supports userborn, https://github.com/nix-community/impermanence/pull/334
      system.activationScripts.createPersistentStorageDirs.deps = ["etc"];

      # activating on a root that is still the disk would bind new empty directories over
      # the running services' state. such a host takes this config with `boot` and a reboot
      system.preSwitchChecks.persistentVolume = ''
        case "$2" in
          switch | test)
            if ! ${pkgs.util-linux}/bin/mountpoint -q ${cfg.persistentStoragePath}; then
              echo "${cfg.persistentStoragePath} is not mounted, apply this configuration with boot and reboot into it"
              exit 1
            fi
            ;;
        esac
      '';
    };
  };
}
