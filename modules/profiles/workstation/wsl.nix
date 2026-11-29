# the workstation's terminal half for a nixos-wsl guest. windows owns the desktop, the
# network and the hardware
{
  modules,
  pkgs,
  username,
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
  users.users.${username}.extraGroups = ["dialout"];

  time.timeZone = "America/Los_Angeles";

  # the windows editor's remote server and other prebuilt FHS binaries want /lib64/ld-linux.
  # the module's default library set covers them
  programs.nix-ld.enable = true;

  environment.systemPackages = with pkgs; [
    rclone

    git
  ];
}
