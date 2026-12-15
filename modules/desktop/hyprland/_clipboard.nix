{
  mainMod,
  sessionTarget,
  ...
}: {
  config,
  lib,
  pkgs,
  ...
}: {
  home.packages = [pkgs.wl-clipboard];

  services = {
    clipse = {
      enable = true;
      systemdTarget = sessionTarget;
    };
    wl-clip-persist = {
      enable = true;
      systemdTargets = sessionTarget;
    };
  };

  # the hm module hardcodes graphical-session.target ordering, which with uwsm's own
  # ordering cycles on stop. then session shutdown never runs and the hyprland env leaks into kde
  systemd.user.services.clipse.Unit = {
    After = lib.mkForce [sessionTarget];
    PartOf = lib.mkForce [sessionTarget];
  };

  wayland.windowManager.hyprland.extraLuaFiles.clipboard.content = pkgs.replaceVars ./_clipboard.lua {
    main_mod = mainMod;
    # kitty, not the default terminal: the window rule matches the class --class sets
    kitty = lib.getExe pkgs.kitty;
    clipse = lib.getExe config.services.clipse.package;
  };
}
