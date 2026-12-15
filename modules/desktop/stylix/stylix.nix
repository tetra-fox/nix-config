{inputs, ...}: {
  flake.modules.nixos.stylix = {pkgs, ...}: {
    imports = [inputs.stylix.nixosModules.stylix];

    # without plasma enabled, nixos skips these and dolphin can't find CatppuccinMocha.colors
    environment.pathsToLink = [
      "/share/color-schemes"
      "/share/plasma"
      "/share/wallpapers"
    ];

    stylix.targets = {
      font-packages.enable = true;
      fontconfig.enable = true;
    };

    stylix = {
      enable = true;
      autoEnable = false;
      polarity = "dark";

      image = ../../../shared/wallpapers/sleepytime.jpg;
      base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base24/catppuccin-mocha.yaml";
      # swap blue and mauve so the primary accent is mauve
      override = {
        base0D = "cba6f7";
        base0E = "89b4fa";
      };

      fonts = {
        serif = {
          package = inputs.apple-fonts.packages.${pkgs.stdenv.hostPlatform.system}.ny;
          name = "New York Small";
        };
        sansSerif = {
          package = pkgs.inter;
          name = "Inter";
        };
        monospace = {
          package = pkgs.nerd-fonts.caskaydia-cove;
          name = "CaskaydiaCove Nerd Font";
        };
        emoji = {
          package = pkgs.apple-color-emoji;
          name = "Apple Color Emoji";
        };
      };

      cursor = {
        package = pkgs.pony-hyprcursors;
        name = "Rainbow-Dash";
        size = 38;
      };

      fonts.sizes.terminal = 10.5;
    };
  };

  flake.modules.homeManager.stylix = {lib, ...}: {
    # stylix's cursor module sets home.pointerCursor's fields but not enable
    home.pointerCursor.enable = true;

    # no browser target: stylix has no zen-browser module, zen themes itself
    stylix.targets = {
      # vscode reads fonts.fontconfig.defaultFonts
      fontconfig.enable = true;
      hyprpaper.enable = true;

      kitty.enable = true;
      gtk.enable = true;
      qt.enable = true;
      hyprland.enable = true;
      helix.enable = true;
    };

    # qt.enable also writes these into the systemd --user env, which every session of
    # this uid shares. hyprland gets qt5ct through its uwsm/env-hyprland.
    # an empty style override counts as unset to qt, so plasma's widgetStyle picks it
    home.sessionVariables = {
      QT_QPA_PLATFORMTHEME = lib.mkForce "kde";
      QT_STYLE_OVERRIDE = lib.mkForce "";
    };
    systemd.user.sessionVariables = {
      QT_QPA_PLATFORMTHEME = lib.mkForce "kde";
      QT_STYLE_OVERRIDE = lib.mkForce "";
    };
  };
}
