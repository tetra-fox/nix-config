{
  flake.modules.homeManager.kitty = {
    config,
    lib,
    ...
  }: {
    programs.kitty = {
      enable = true;

      enableGitIntegration = true;
      shellIntegration.enableZshIntegration = true;
    };

    my.defaultApps = {
      terminal = lib.getExe config.programs.kitty.package;
      terminalDesktopId = "kitty.desktop";
    };
  };
}
