{
  inputs,
  username,
  ...
}: {
  imports = [inputs.nixos-wsl.nixosModules.default];

  wsl = {
    enable = true;
    defaultUser = username;
    # cuda through the windows nvidia driver
    useWindowsDriver = true;
    # usbipd-win on the windows side attaches a device on demand
    usbip.enable = true;
    # zsh-autocomplete walks the windows PATH over 9p on every prompt. windows tools are
    # called by absolute path
    wslConf.interop.appendWindowsPath = false;
    # wsl's own WSLInterop registration is missing after wsl idles the distro down with
    # `systemctl poweroff` and starts it again in the same vm, and every .exe then fails
    # with ENOEXEC. this registers it through systemd-binfmt on each start
    interop.register = true;
  };

  # nixos-wsl only relaxes classic sudo, and the user has no password. `wsl -u root` is
  # root anyway
  security.sudo-rs.wheelNeedsPassword = false;
}
