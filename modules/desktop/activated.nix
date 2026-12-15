{inputs, ...}: {
  flake.modules.homeManager.activated = {pkgs, ...}: {
    imports = [inputs.activated.homeManagerModules.default];

    # the unit hangs off graphical-session.target, which hyprland (uwsm) and plasma both reach
    services.activated = {
      enable = true;
      font = "${pkgs.segoe-ui}/share/fonts/truetype/Segoe UI.ttf";
    };
  };
}
