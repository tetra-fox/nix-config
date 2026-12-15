{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.modules) darwin homeManager;
in {
  # 2020 13" macbook pro (intel, MacBookPro16,2)
  easy-hosts.hosts.myputer = {
    class = "darwin";
    nixpkgs = inputs.nixpkgs-darwin;
    modules = [
      ({config, ...}: {
        imports = [
          darwin.workstation
          darwin.zen-browser
        ];

        home-manager.users.${config.lab.user}.imports = [(import ./_home.nix {inherit homeManager;})];

        networking.applicationFirewall = {
          enable = true;
          allowSigned = true;
          allowSignedApp = true;
        };

        # gui apps and mac-only tooling only, generic cli lives in home/
        homebrew = {
          enable = true;

          onActivation = {
            # the cask json api refreshes on its own, brew itself doesn't. without this they drift
            # until casks fail with "undefined method 'command_wrapper'"
            autoUpdate = true;
            upgrade = false;
            cleanup = "uninstall";
          };

          taps = [
            "rhettbull/osxphotos"
          ];

          brews = [
            "ddcctl" # external display brightness over ddc, mac-only
            "pipx" # nixpkgs pipx fails its test suite on x86_64-darwin
            "hatch" # ditto
            "libimobiledevice" # ios device pairing wants the brew build
            "rhettbull/osxphotos/osxphotos"
            "podman" # backs podman-desktop
            "portaudio" # native build dep for audio tooling
            "carthage"
            "swiftformat"
            "swiftgen"
            "xcodegen"
          ];

          casks = [
            "1password-cli@beta"
            "1password@beta"
            "ableton-live-suite"
            "blackhole-2ch"
            "caldigit-thunderbolt-charging"
            "coconutbattery"
            "dbeaver-community"
            "discord"
            "elmedia-player"
            "focusrite-control"
            "google-chrome"
            "grandperspective"
            "handbrake-app"
            "hex-fiend"
            "insomnia"
            "keka"
            "kicad"
            "macs-fan-control"
            "mp3tag"
            "native-access"
            "notion"
            "obs"
            "obsidian"
            "openrgb"
            "parsec"
            "plugdata"
            "prismlauncher"
            "rar"
            "raycast"
            "rectangle"
            "rekordbox"
            "signal"
            "splice"
            "spotify"
            "steam"
            "telegram"
            "temurin"
            "temurin@17"
            "tor-browser"
            "transmission"
            "ultimate-vocal-remover"
            "unnaturalscrollwheels"
            "wireshark-app"
            "xld"
            "youlean-loudness-meter"
            # zen's flake only builds aarch64-darwin
            "zen"
          ];
        };

        system = {
          defaults = {
            dock = {
              autohide = false;
              magnification = false;
              show-recents = false;
              tilesize = 38;
              expose-group-apps = false;
              wvous-br-corner = 14; # bottom-right hot corner: quick note

              persistent-apps = [
                "/Applications/Zen.app"
                "/Applications/Telegram.app"
                "/Applications/Discord.app"
                "/System/Applications/Messages.app"
                "/Applications/Notion.app"
                "/Applications/Ableton Live 12 Suite.app"
                "/Applications/rekordbox 7/rekordbox.app"
                "/Applications/DaVinci Resolve/DaVinci Resolve.app"
                "/System/Applications/Music.app"
                "/Users/${config.lab.user}/Applications/Home Manager Apps/VSCodium.app"
                "/Users/${config.lab.user}/Applications/Home Manager Apps/Ghostty.app"
                "/System/Applications/System Settings.app"
              ];
            };

            finder = {
              AppleShowAllFiles = true;
              AppleShowAllExtensions = true;
              FXDefaultSearchScope = "SCcf"; # search the current folder, not This Mac
              FXPreferredViewStyle = "clmv"; # column view
              FXRemoveOldTrashItems = true;
              NewWindowTarget = "Home";
              ShowExternalHardDrivesOnDesktop = true;
              ShowHardDrivesOnDesktop = true;
              ShowMountedServersOnDesktop = true;
              ShowRemovableMediaOnDesktop = true;
            };

            trackpad = {
              Clicking = true; # tap to click
              TrackpadRightClick = true;
              FirstClickThreshold = 1; # medium click pressure
              SecondClickThreshold = 1;
              TrackpadThreeFingerTapGesture = 0; # no three-finger look-up
            };

            # rectangle owns window management
            WindowManager = {
              GloballyEnabled = false; # stage manager
              EnableTiledWindowMargins = false;
              EnableTilingByEdgeDrag = false;
              EnableTilingOptionAccelerator = false;
              EnableTopTilingByEdgeDrag = false;
            };

            menuExtraClock = {
              Show24Hour = true;
              ShowDayOfWeek = true;
              ShowSeconds = true;
              ShowDate = 0; # only when space allows
            };

            loginwindow.GuestEnabled = false;

            SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;

            CustomUserPreferences = {
              # don't litter network shares with .DS_Store
              "com.apple.desktopservices".DSDontWriteNetworkStores = true;
              # pressing fn starts dictation
              "com.apple.HIToolbox".AppleFnUsageType = 3;

              # sparkle updater state deliberately not pinned
              "com.knollsoft.Rectangle" = {
                alternateDefaultShortcuts = true;
                footprintAnimationDurationMultiplier = "0.75";
                hideMenubarIcon = true;
                launchOnLogin = true;
                subsequentExecutionMode = 1;
                reflowTodo = {
                  keyCode = 45;
                  modifierFlags = 786432;
                };
                toggleTodo = {
                  keyCode = 11;
                  modifierFlags = 786432;
                };
              };
            };

            NSGlobalDomain = {
              AppleInterfaceStyle = "Dark";
              AppleShowAllExtensions = true;
              AppleKeyboardUIMode = 3; # full keyboard access
              AppleICUForce24HourTime = true;
              AppleMeasurementUnits = "Centimeters";
              AppleMetricUnits = 1;
              AppleTemperatureUnit = "Celsius";
              KeyRepeat = 2;
              InitialKeyRepeat = 25;
              ApplePressAndHoldEnabled = false; # hold-to-repeat, not the accent picker
              NSAutomaticCapitalizationEnabled = false;
              NSAutomaticDashSubstitutionEnabled = false;
              NSAutomaticPeriodSubstitutionEnabled = false;
              NSAutomaticQuoteSubstitutionEnabled = false;
              NSAutomaticSpellingCorrectionEnabled = false;
            };
          };

          # no nix-darwin option for these
          activationScripts.postActivation.text = ''
            nvram boot-args="-v"

            # never sleep on ac: a sleeping mac drops ssh and won't wake on an incoming syn
            pmset -b displaysleep 2 sleep 30 disksleep 10 powernap 0 proximitywake 0 womp 0
            pmset -c displaysleep 10 sleep 0 disksleep 10 powernap 1 proximitywake 1 womp 1
            pmset -a hibernatemode 3 lidwake 1

            # ByHost prefs, CustomUserPreferences can't reach them. ctrl/cmd swap on the corsair
            # keyboard (vendor 6940, product 7037). hid usage ids: e0=lctrl e3=lcmd e4=rctrl e7=rcmd
            sudo -u ${config.lab.user} defaults -currentHost write -g com.apple.keyboard.modifiermapping.6940-7037-0 -array \
              '{HIDKeyboardModifierMappingSrc=30064771299;HIDKeyboardModifierMappingDst=30064771296;}' \
              '{HIDKeyboardModifierMappingSrc=30064771303;HIDKeyboardModifierMappingDst=30064771300;}' \
              '{HIDKeyboardModifierMappingSrc=30064771300;HIDKeyboardModifierMappingDst=30064771303;}' \
              '{HIDKeyboardModifierMappingSrc=30064771296;HIDKeyboardModifierMappingDst=30064771299;}'
            sudo -u ${config.lab.user} defaults -currentHost write com.apple.screensaver idleTime -int 1200
            sudo -u ${config.lab.user} defaults -currentHost write com.apple.screensaver showClock -bool false
          '';

          # paws off!
          stateVersion = 6;
        };
      })
      # workarounds for the platform pin, apart from the host's own choices
      ./_quirks.nix
    ];
  };
}
