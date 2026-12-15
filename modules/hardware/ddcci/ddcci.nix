{
  flake.modules.nixos.ddcci = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.lab.ddcci;

    # ddcci_remove matches children against client instead of &client->dev, so
    # deleting an i2c client leaves its ddcciN registered and re-probing hits EEXIST
    # TODO: drop once upstream fixes it, https://gitlab.com/ddcci-driver-linux/ddcci-driver-linux/-/blob/bbb7553373f815d78e93a4a9f071ce968563694a/ddcci/ddcci.c#L1783
    driver = config.boot.kernelPackages.ddcci-driver.overrideAttrs (old: {
      patches = (old.patches or []) ++ [./remove-children.patch];
    });

    attach = pkgs.writeShellApplication {
      name = "ddcci-attach";
      runtimeInputs = [pkgs.i2c-tools pkgs.coreutils]; # i2ctransfer for the 0x50 EDID probe, timeout/sleep around it
      text = builtins.readFile ./ddcci-attach.sh;
    };
  in {
    options.lab.ddcci.forceProbe = lib.mkEnableOption ''
      forcing the ddcci attach on nvidia, which won't auto-bind. leave off on
      intel/amd
    '';

    config = {
      hardware.i2c.enable = true;
      # the seat's uaccess acl only covers an active local session, not ssh or pre-login
      users.users.${config.lab.user}.extraGroups = [config.hardware.i2c.group];

      # registers each DDC/CI monitor as /sys/class/backlight/ddcci*
      boot.extraModulePackages = [driver];
      boot.kernelModules = ["ddcci_backlight"];

      # its udev rule makes the backlight node video-group-writable, so a user in
      # video sets brightness without root
      environment.systemPackages = [pkgs.brightnessctl];
      services.udev.packages = [pkgs.brightnessctl];

      # nvidia doesn't auto-attach ddcci_backlight, so bind on drm hotplug (fires
      # on boot mode-set, plug/unplug, and resume) once the monitor is awake
      services.udev.extraRules = lib.mkIf cfg.forceProbe ''
        SUBSYSTEM=="drm", ACTION=="change", ENV{HOTPLUG}=="1", TAG+="systemd", ENV{SYSTEMD_WANTS}+="ddcci-attach.service"
      '';

      systemd.services.ddcci-attach = lib.mkIf cfg.forceProbe {
        description = "bind ddcci to each nvidia i2c bus that answers DDC/CI";
        # after multi-user with the implicit Before cleared, so it never holds up login
        wantedBy = ["multi-user.target"];
        after = ["multi-user.target"];
        before = lib.mkForce [];
        # hotplug bursts fire many starts
        startLimitIntervalSec = 0;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe attach;
        };
      };
    };
  };
}
