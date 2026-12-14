# the workstation's terminal half for a nixos-wsl guest. windows owns the desktop, the
# network and the hardware
{
  config,
  lib,
  modules,
  pkgs,
  ...
}: {
  imports = [
    modules.profiles.base.wsl

    modules.toolsets.net.system
    modules.toolsets.observe.system

    modules.services.ollama.system
    modules.services.podman.system
    modules.cli.nix-index.system
    modules.cli.yazi.system
  ];

  # usb serial devices attached through usbip, uaccess doesn't tag tty devices
  users.users.${config.lab.user}.extraGroups = ["dialout"];

  time.timeZone = "America/Los_Angeles";

  # the windows editor's remote server and other prebuilt FHS binaries want /lib64/ld-linux.
  # the module's default library set covers them
  programs.nix-ld.enable = true;

  # nvidia-smi from the windows driver runs through nix-ld and dlopens libnvidia-ml, which
  # nixos-wsl links into /run/opengl-driver/lib. nix-ld.libraries only takes store packages,
  # so the module's own path is restated with the driver dir after it
  environment.sessionVariables.NIX_LD_LIBRARY_PATH = lib.mkForce [
    "/run/current-system/sw/share/nix-ld/lib"
    "/run/opengl-driver/lib"
  ];

  environment.systemPackages = with pkgs; [
    rclone

    git

    # lsusb, to see what usbipd-win attached
    usbutils
  ];
}
