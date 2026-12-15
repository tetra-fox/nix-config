{
  flake.modules.nixos.piper = {pkgs, ...}: {
    # ratbagd is dbus-activated, so it only runs while piper or ratbagctl is talking to it
    services.ratbagd.enable = true;
    environment.systemPackages = [pkgs.piper];
  };
}
