# the nixos baseline minus what windows owns under wsl: the loader and dns.
# subtracts from system.nix instead of sharing a nested module with it, since moving
# system.nix's imports a level deeper reorders list options on every other host
{
  lib,
  modules,
  ...
}: {
  imports = [
    ./system.nix
    modules.platform.wsl.system
  ];

  disabledModules = [
    modules.platform.systemd-boot.system
    modules.platform.lanzaboote.system
  ];

  # wsl writes /etc/resolv.conf itself
  services.resolved.enable = lib.mkForce false;

  # windows sizes the vm's swap
  zramSwap.enable = false;
}
