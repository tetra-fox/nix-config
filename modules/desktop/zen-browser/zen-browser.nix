{inputs, ...}: {
  flake.modules.homeManager.zen-browser = {
    config,
    lib,
    pkgs,
    ...
  }: let
    extensionPolicy = import ./_extension-policy.nix {inherit pkgs lib;};
  in {
    imports = [inputs.zen-browser.homeModules.beta];

    options.my.zen-browser.bookmarks = lib.mkOption {
      type = with lib.types; listOf anything;
      default = [];
      description = "bookmarks in home-manager bookmarks.settings format; personal data is injected by the profile, this module stores none";
    };

    config = {
      # finalPackage, not the flake package: it carries the policies configured below
      my.autostart.apps.zen.exec = lib.getExe config.programs.zen-browser.finalPackage;

      programs.zen-browser = {
        enable = true;

        # in the wrapper so systemd launches get it too. the fractional-scale pref
        # below only applies on native wayland
        env.MOZ_ENABLE_WAYLAND = "1";

        policies.ExtensionSettings = extensionPolicy;

        profiles.${config.home.username} = {
          id = 0;
          isDefault = true;

          # no smoothfox, zen ships its own scrolling prefs
          presets.betterfox.enable = true;

          settings = {
            "browser.startup.homepage" = "about:blank";
            "browser.newtabpage.enabled" = false;
            "extensions.activeThemeID" = "{f2b832a9-f0f5-4532-934c-74b25eb23fb9}";
            "browser.ml.chat.shortcuts" = false;

            # mv3 addons get their host permissions without a per-site click.
            # already zen's default, pinned
            "extensions.originControls.grantByDefault" = true;

            "devtools.jsonview.enabled" = true;

            # fractional scaling renders extension popups oversized and blurry on hyprland
            # https://bugzilla.mozilla.org/show_bug.cgi?id=1849109
            "widget.wayland.fractional-scale.enabled" = false;

            "media.eme.enabled" = true;
            "media.gmp-widevinecdm.enabled" = true;

            "signon.rememberSignons" = false;
            "extensions.formautofill.addresses.enabled" = false;
            "extensions.formautofill.creditCards.enabled" = false;
            "browser.download.always_ask_before_handling_new_types" = false;
          };

          bookmarks = {
            force = true;
            settings = config.my.zen-browser.bookmarks;
          };
        };
      };
    };
  };

  # zen comes from the homebrew cask here, the zen flake has no x86_64-darwin build.
  # policies go through user defaults because a policies.json inside the bundle breaks
  # its codesign seal and spctl rejects the app
  flake.modules.darwin.zen-browser = {
    config,
    lib,
    pkgs,
    ...
  }: {
    system = {
      defaults.CustomUserPreferences."app.zen-browser.zen" = {
        # without this the keys below are read and discarded
        EnterprisePoliciesEnabled = true;

        ExtensionSettings = import ./_extension-policy.nix {inherit pkgs lib;};

        # policy form of the pref pinned in the home-manager face
        Preferences."extensions.originControls.grantByDefault" = {
          Value = true;
          Status = "locked";
        };
      };

      # the dmg isn't stapled, so gatekeeper fetches the notarization ticket on first
      # launch and a failed lookup reads as a malware warning. brew upgrades replace
      # the bundle, so check every activation. stapling needs network, warn on failure
      # TODO: drop once upstream staples its release builds
      activationScripts.postActivation.text = ''
        if [ -d /Applications/Zen.app ] && ! sudo -u ${config.lab.user} xcrun stapler validate -q /Applications/Zen.app; then
          sudo -u ${config.lab.user} xcrun stapler staple /Applications/Zen.app \
            || echo "zen: could not staple the notarization ticket, needs network"
        fi
      '';
    };
  };
}
