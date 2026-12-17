{
  config,
  lib,
  pkgs,
  ...
}: {
  programs.hyprshot.enable = true;

  wayland.windowManager.hyprland.extraLuaFiles."screen-capture".content = pkgs.replaceVars ./_screen-capture.lua {
    hyprshot = lib.getExe config.programs.hyprshot.package;
    capture_region = config.my.defaultApps.captureRegion;
    record_region = config.my.defaultApps.recordRegion;
  };
}
