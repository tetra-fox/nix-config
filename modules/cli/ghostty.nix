{
  flake.modules.homeManager.ghostty = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (pkgs.stdenv.hostPlatform) isDarwin;
    inherit (config.programs.ghostty) package;
  in {
    my.defaultApps = {
      # the macos binary refuses to open a window from the cli, only the app bundle does
      terminal =
        if isDarwin
        then "open -na ${package}/Applications/Ghostty.app"
        else lib.getExe package;
      # the linux entry is named after the app id, which is also the macos bundle id
      terminalDesktopId = "com.mitchellh.ghostty.desktop";
    };

    programs.ghostty = {
      enable = true;
      # nixpkgs' ghostty is linux-only, darwin gets ghostty-bin
      package =
        if isDarwin
        then pkgs.ghostty-bin
        else pkgs.ghostty;

      enableZshIntegration = true;

      settings = {
        shell-integration-features = "no-cursor,sudo";

        theme = "Lovelace";
        background = "#101013";
        palette = ["8=#414458"];

        font-family = "CaskaydiaCove Nerd Font Mono";
        font-size = 13;

        background-opacity = 0.7;
        background-blur = true;

        cursor-style-blink = true;

        keybind = ["global:cmd+grave_accent=toggle_quick_terminal"];
        quick-terminal-position = "top";
        quick-terminal-space-behavior = "move";

        macos-titlebar-style = "tabs";

        scrollback-limit = 100000000;
      };
    };
  };
}
