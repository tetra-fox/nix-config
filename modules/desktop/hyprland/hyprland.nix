{inputs, ...}: let
  mainMod = "SUPER";
  # uwsm's unit for the hyprland session. graphical-session.target, the hm default for
  # session services, is reached by plasma too
  sessionTarget = "wayland-session@hyprland.desktop.target";
  args = {inherit mainMod sessionTarget;};
in {
  flake.modules.nixos.hyprland = {pkgs, ...}: let
    hyprlandPkgs = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system};
  in {
    programs.hyprland = {
      enable = true;
      withUWSM = true;
      package = hyprlandPkgs.hyprland;
      # built against the same hyprland, nixpkgs' portal links the release libs
      portalPackage = hyprlandPkgs.xdg-desktop-portal-hyprland;
    };

    nix.settings = {
      substituters = ["https://hyprland.cachix.org"];
      trusted-public-keys = ["hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="];
    };

    security.pam.services.quickshell = {};

    xdg.portal = {
      enable = true;
      extraPortals = [pkgs.xdg-desktop-portal-gtk];
    };

    environment.systemPackages = with pkgs; [
      qt5.qtwayland
      qt6.qtwayland
      libnotify
    ];
  };

  flake.modules.homeManager.hyprland = {
    pkgs,
    config,
    lib,
    ...
  }: {
    imports = [
      (lib.modules.importApply ./_hyprpaper.nix args)
      ./_hyprcursor.nix
      (lib.modules.importApply ./_hypridle.nix args)
      (lib.modules.importApply ./_quickshell args)
      (lib.modules.importApply ./_clipboard.nix args)
      ./_screen-capture.nix
      ./_1password.nix
    ];

    config = {
      my.autostart.targets = [sessionTarget];

      home.packages = with pkgs; [
        app2unit
        hyprshutdown
      ];

      # uwsm sources this for the hyprland session only, and unlike hl.env or
      # home.sessionVariables it reaches app2unit-launched units. stylix pins the
      # global QT_* to plasma's, SSH_ASKPASS is otherwise only set by plasma6.nix's mkDefault
      xdg.configFile."uwsm/env-hyprland".text = ''
        export QT_QPA_PLATFORMTHEME=qt5ct
        export QT_STYLE_OVERRIDE=kvantum
        export SSH_ASKPASS=${lib.getExe' pkgs.kdePackages.ksshaskpass "ksshaskpass"}
      '';

      home.sessionVariables = {
        NIXOS_OZONE_WL = "1";

        XDG_SESSION_TYPE = "wayland";

        GDK_BACKEND = "wayland,x11,*";
        CLUTTER_BACKEND = "wayland";

        QT_QPA_PLATFORM = "wayland;xcb";
        QT_AUTO_SCREEN_SCALE_FACTOR = "1";
        QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
      };

      wayland.windowManager.hyprland = {
        enable = true;
        systemd.enable = false;
        package = null;
        portalPackage = null;

        configType = "lua";

        extraLuaFiles = {
          config = ./_lua/config.lua;
          # not run through replaceVars: its @DEFAULT_AUDIO_SINK@ tokens would trip the leftover-token check
          media = ./_lua/media.lua;
          bindings.content = pkgs.replaceVars ./_lua/bindings.lua {
            inherit (config.my.defaultApps) terminal launcher;
            file_manager = config.my.defaultApps.fileManager;
            main_mod = mainMod;
            app2unit = lib.getExe pkgs.app2unit;
            hyprpicker = "${pkgs.hyprpicker}/bin/hyprpicker";
          };
        };
      };
    };
  };
}
