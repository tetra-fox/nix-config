{
  config,
  lib,
  pkgs,
  main_mod,
  ...
}: {
  home.packages = [pkgs.wl-clipboard];

  services = {
    clipse = {
      enable = true;
      systemdTarget = "wayland-session@hyprland.desktop.target";
    };
    wl-clip-persist = {
      enable = true;
      systemdTargets = "wayland-session@hyprland.desktop.target";
    };
  };

  # the hm module hardcodes graphical-session.target ordering, which with uwsm's own
  # ordering cycles on stop. then session shutdown never runs and the hyprland env leaks into kde
  systemd.user.services.clipse.Unit = let
    target = config.services.clipse.systemdTarget;
  in {
    After = lib.mkForce [target];
    PartOf = lib.mkForce [target];
  };

  wayland.windowManager.hyprland.extraLuaFiles.clipboard.content = pkgs.replaceVars ./_clipboard.lua {
    inherit main_mod;
    kitty = lib.getExe pkgs.kitty;
    clipse = lib.getExe config.services.clipse.package;
  };
}
