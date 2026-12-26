{inputs, ...}: {
  flake.modules.nixos.kde = {
    pkgs,
    lib,
    ...
  }: {
    services = {
      # reaches every session: drkonqi's coredump hook, ~/.config/kdedefaults on XDG_CONFIG_DIRS,
      # geoclue2, and kde-gtk-config writing the shared dconf db (`dconf reset` undoes a leak)
      desktopManager.plasma6.enable = true;

      orca.enable = false;
      power-profiles-daemon.enable = false;
      # plasma6.nix sets it without mkDefault. only systemsettings' users page reads it
      accounts-daemon.enable = lib.mkForce false;
    };

    programs.kde-pim.enable = false;

    environment.systemPackages = [
      # meta+middle maximize toggle and meta+right raise, kwin finds it through QT_PLUGIN_PATH
      (pkgs.callPackage ./_meta-click {})
      # plasma6.nix ships nothing from oxygen, and the home face picks its style and decoration
      pkgs.kdePackages.oxygen
    ];

    # union stays. plasma-workspace still puts its style plugin on
    # QT_PLUGIN_PATH, and without share/union in the profile it segfaults kcm_style
    environment.plasma6.excludePackages = with pkgs.kdePackages; [
      elisa
      khelpcenter
      krdp
      plasma-keyboard
      qtvirtualkeyboard
      aurorae
      qrca
    ];

    # plasma6 puts pam_kwallet on login, which every session uses. only plasma's logout reaps
    # the kwalletd it starts, so other sessions stay "closing" in logind. kwallet is unused
    security.pam.services.login.kwallet.enable = lib.mkForce false;
    security.pam.services.kde.kwallet.enable = lib.mkForce false;
  };

  flake.modules.homeManager.kde = {
    config,
    lib,
    osConfig,
    ...
  }: let
    sans = config.stylix.fonts.sansSerif.name;
    mono = config.stylix.fonts.monospace.name;
    trayShown = [
      "org.kde.plasma.volume"
      "org.kde.plasma.bluetooth"
      "org.kde.plasma.brightness"
      "org.kde.plasma.networkmanagement"
      "org.kde.plasma.clipboard"
    ];
  in {
    imports = [inputs.plasma-manager.homeModules.plasma-manager];

    my.autostart.targets = ["plasma-workspace.target"];

    # plasma-manager writes only the keys set here, each activation.
    # everything else stays editable from systemsettings
    programs.plasma = {
      enable = true;

      workspace = {
        lookAndFeel = "org.kde.oxygen";
        wallpaperPlainColor = "0,0,0";
      };

      fonts = {
        general = {
          family = sans;
          pointSize = 10;
        };
        fixedWidth = {
          family = mono;
          pointSize = 10;
        };
        small = {
          family = sans;
          pointSize = 8;
        };
        toolbar = {
          family = sans;
          pointSize = 10;
        };
        menu = {
          family = sans;
          pointSize = 10;
        };
        windowTitle = {
          family = sans;
          pointSize = 10;
        };
      };

      panels = [
        {
          location = "bottom";
          # plasma numbers screens by kwin output priority, 0 is the primary
          screen = 0;
          height = 46;
          floating = true;
          widgets = [
            {
              kickoff = {
                sortAlphabetically = true;
                compactDisplayStyle = true;
                settings.General = {
                  highlightNewlyInstalledApps = false;
                  switchCategoryOnHover = true;
                };
              };
            }
            "org.kde.plasma.pager"
            {iconTasks.launchers = ["preferred://browser"];}
            "org.kde.plasma.marginsseparator"
            {
              systemTray.items = {
                shown = trayShown;
                # without weather. shown items have to be listed here too
                extra =
                  trayShown
                  ++ [
                    "org.kde.plasma.cameraindicator"
                    "org.kde.plasma.notifications"
                    "org.kde.plasma.manage-inputmethod"
                    "org.kde.plasma.mediacontroller"
                    "org.kde.plasma.devicenotifier"
                    "org.kde.kscreen"
                    "org.kde.plasma.keyboardlayout"
                    "org.kde.plasma.printmanager"
                    "org.kde.plasma.battery"
                    "org.kde.plasma.keyboardindicator"
                  ];
              };
            }
            {
              digitalClock = {
                # no font set, so plasma sizes both lines to the panel height
                date = {
                  format.custom = "ddd d MMM";
                  position = "belowTime";
                };
                # LC_TIME is en_GB for the 24h clock, which also means monday
                calendar.firstDayOfWeek = "sunday";
              };
            }
            "org.kde.plasma.showdesktop"
          ];
        }
      ];

      shortcuts = {
        kwin = {
          "Kill Window" = "Meta+Q";
          Overview = "Meta+Tab";
          "Walk Through Windows" = "Alt+Tab";
          # frees Meta+Shift+Esc for the system monitor. nothing here uses the input capture portal
          disableInputCapture = [];
        };
        # frees Meta+Q for Kill Window
        plasmashell."manage activities" = [];
        ksmserver."Lock Session" = ["Screensaver" "Meta+Esc"];
        # its default is Meta+Esc, which the lock takes
        "services/org.kde.plasma-systemmonitor.desktop"._launch = "Meta+Shift+Esc";
      };

      hotkeys.commands = {
        launcher = {
          key = "Meta+Space";
          command = config.my.defaultApps.launcher;
        };
        # 1password's own portal shortcut only registers with the session it started in
        onepassword-quick-access = {
          key = "Ctrl+Shift+Space";
          command = "${lib.getExe' osConfig.programs._1password-gui.package "1password"} --quick-access";
        };
        # kwin matches a shifted digit by the symbol it types, so these are ctrl+shift+4 and 5
        capture-region = {
          key = "Ctrl+$";
          command = config.my.defaultApps.captureRegion;
        };
        record-region = {
          key = "Ctrl+%";
          command = config.my.defaultApps.recordRegion;
        };
      };

      powerdevil.AC = {
        autoSuspend.action = "nothing";
        dimDisplay.idleTimeout = config.my.idle.dimAfter;
        turnOffDisplay.idleTimeout = config.my.idle.displaysOffAfter;
      };

      kwin = {
        nightLight.enable = true;
        effects.windowOpenClose.animation = "glide";
      };

      input = {
        keyboard = {
          repeatRate = 60;
          numlockOnStartup = "on";
        };
      };

      configFile = {
        # plasma-manager writes the timeout but not this switch, and the timeout is ignored while it is false
        powerdevilrc."AC/Display".TurnOffDisplayWhenIdle = true;
        kdeglobals = {
          General = {
            TerminalApplication = config.my.defaultApps.terminal;
            # kio names the launched unit and app id after it, and falls back to konsole's
            TerminalService = config.my.defaultApps.terminalDesktopId;
            XftAntialias = true;
            XftHintStyle = "hintmedium";
            XftSubPixel = "none";
            # oxygen dark has a TintFactor, so this tints the whole palette
            AccentColor = "184,117,220";
          };
          KDE.AnimationDurationFactor = 0.75;
          # installed by hand through get new sounds into ~/.local/share/sounds
          Sounds.Theme = "Windows7";
        };

        kwinrc."org.kde.kdecoration2".theme = "Oxygen";
        oxygenrc = {
          ActiveShadow.Enabled = false;
          Windeco.ButtonSize = "ButtonSmall";
        };

        # any kde app dbus-activates kded6, whose gtkconfig module overwrites stylix's gtk files and
        # dconf keys with breeze light. kde-gtk-config is a required plasma6 package, so it can't be excluded
        kded6rc.Module-gtkconfig.autoload = false;

        baloofilerc."Basic Settings"."Indexing-Enabled" = false;

        # meta+drag raises the window it moves. meta+right raise and meta+middle maximize
        # live in the meta-click kwin plugin (nixos face)
        kwinrc.MouseBindings.CommandAll1 = "Activate, raise and move";

        # pam_kwallet is off in the nixos face, this stops the first-use wizard
        kwalletrc.Wallet = {
          Enabled = false;
          "First Use" = false;
        };

        kwriterc = {
          General."Show Menu Bar" = false;
          "KTextEditor Renderer"."Text Font" = "${mono},12,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0";
        };
      };
    };
  };
}
