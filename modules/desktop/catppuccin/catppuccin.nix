{
  flake.modules.homeManager.catppuccin = {lib, ...}: {
    # stylix's fonts template hardcodes workbench.colorTheme = "Stylix", so force catppuccin's
    programs.vscodium.profiles.default.userSettings."workbench.colorTheme" =
      lib.mkForce "Catppuccin Mocha";

    # fonts stay managed by stylix
    stylix.targets.vscode.colors.enable = false;
  };
}
