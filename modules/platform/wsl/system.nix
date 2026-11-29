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
  };

  # nixos-wsl only relaxes classic sudo, and the user has no password. `wsl -u root` is
  # root anyway
  security.sudo-rs.wheelNeedsPassword = false;
}
