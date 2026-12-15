{
  pkgs,
  lib,
  ...
}: let
  scales = import ./display-scales.nix;
  main_scale = scales.main;
  side_scale = scales.side;
in {
  wayland.windowManager.hyprland.extraLuaFiles.displays.content = pkgs.replaceVars ./hyprland-displays.lua {
    main_scale = builtins.toJSON main_scale;
    side_scale = builtins.toJSON side_scale;
    # force_zero_scaling leaves xwayland clients to scale themselves, steam and xft
    # apps read the factor from Xft.dpi. it's one value, so it follows the main display
    xresources = pkgs.writeText "hyprland-xresources" ''
      Xft.dpi: ${toString (builtins.floor (main_scale * 96 + 0.5))}
    '';
    xrdb = lib.getExe pkgs.xrdb;
  };
}
