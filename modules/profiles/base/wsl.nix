# the nixos baseline under wsl. windows owns the loader and dns, so no boot profile and no resolved
{
  lib,
  modules,
  ...
}: {
  imports = [
    ./system.nix
    modules.platform.wsl.system
  ];

  # wsl writes /etc/resolv.conf itself
  services.resolved.enable = lib.mkForce false;

  # windows sizes the vm's swap
  zramSwap.enable = false;
}
