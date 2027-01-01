{fleet, ...}: {
  flake.modules.homeManager.vscode = {
    config,
    pkgs,
    lib,
    ...
  }: let
    # vscode's default font list starts with "Droid Sans Mono", which fontconfig swaps for noto sans
    # mono, losing nerd font glyphs. the fontconfig list is empty on darwin, which has no stylix
    monospace =
      if config.fonts.fontconfig.defaultFonts.monospace != []
      then lib.head config.fonts.fontconfig.defaultFonts.monospace
      else "Cascadia Code";
  in {
    imports = [
      ./_languages/astro.nix
      ./_languages/caddy.nix
      ./_languages/cpp.nix
      ./_languages/go.nix
      ./_languages/godot.nix
      ./_languages/java.nix
      ./_languages/json.nix
      ./_languages/just.nix
      ./_languages/kdl.nix
      ./_languages/lua.nix
      ./_languages/markdown.nix
      (lib.modules.importApply ./_languages/nix.nix {inherit fleet;})
      ./_languages/python.nix
      ./_languages/qml.nix
      ./_languages/rust.nix
      ./_languages/shell.nix
      ./_languages/sieve.nix
      ./_languages/slang.nix
      ./_languages/svelte.nix
      ./_languages/tailwind.nix
      ./_languages/toml.nix
      ./_languages/typescript.nix
      ./_languages/wgsl.nix
      ./_languages/yaml.nix
    ];

    # vscodium-devpodcontainers shells out to the devpod cli
    home.packages = [pkgs.devpod];

    programs.vscodium = {
      enable = true;
      mutableExtensionsDir = false;

      argvSettings = {
        # https://github.com/3timeslazy/vscodium-devpodcontainers#requirements
        "enable-proposed-api" = ["3timeslazy.vscodium-devpodcontainers"];
        "enable-crash-reporter" = false;
        "password-store" = "basic";
      };

      profiles.default = {
        extensions = with pkgs.open-vsx; [
          catppuccin.catppuccin-vsc
          vscode-icons-team.vscode-icons

          albert.tabout
          anthropic.claude-code
          sst-dev.opencode
          esbenp.prettier-vscode
          oxc.oxc-vscode
          editorconfig.editorconfig
          mkhl.direnv
          jeanp413.open-remote-ssh
          ultram4rine.vscode-choosealicense
          pkgs.open-vsx."3timeslazy".vscodium-devpodcontainers
        ];

        userSettings = {
          "workbench.colorTheme" = "Catppuccin Mocha";
          "workbench.iconTheme" = "vscode-icons";
          "workbench.startupEditor" = "none";

          "editor.fontFamily" = "'${monospace}', monospace";
          "editor.fontLigatures" = true;
          "editor.formatOnSave" = true;
          "editor.stickyScroll.enabled" = true;

          "files.eol" = "\n";
          "files.insertFinalNewline" = true;
          "files.trimFinalNewlines" = true;
          "files.trimTrailingWhitespace" = true;

          "terminal.integrated.fontFamily" = "'${monospace}', monospace";
          "terminal.integrated.fontLigatures.enabled" = true;

          "git.autofetch" = true;
          "git.confirmSync" = false;
          "git.enableSmartCommit" = true;
          "git.inputValidation" = true;
          "git.inputValidationSubjectLength" = 50;
          "git.inputValidationLength" = 72;

          "telemetry.telemetryLevel" = "off";

          # nix manages the editor and extensions, so the editor's own updaters stay off
          "update.mode" = "none";
          "extensions.autoCheckUpdates" = false;
          "extensions.autoUpdate" = "off";

          "prettier.prettierPath" = "${pkgs.prettier}/lib/node_modules/prettier";

          "claudeCode.preferredLocation" = "sidebar";
          "claudeCode.claudeProcessWrapper" = "${pkgs.claude-code}/bin/claude";
        };
      };
    };
  };
}
