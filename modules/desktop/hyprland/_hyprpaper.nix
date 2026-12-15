{sessionTarget, ...}: {
  # the wallpaper itself comes from stylix's hyprpaper target
  services.hyprpaper = {
    enable = true;
    # plasma reaches the hm default too. hyprpaper then talks to kwin and segfaults in
    # hyprtoolkit's layer-surface configure
    systemdTarget = sessionTarget;
  };
}
