{
  flake.modules.nixos.onepassword = {config, ...}: {
    # needed for browser integration
    programs._1password.enable = true;
    programs._1password-gui = {
      enable = true;
      polkitPolicyOwners = [config.lab.user];
    };

    environment.etc."1password/custom_allowed_browsers" = {
      text = "zen\n";
      mode = "0755";
    };
  };

  flake.modules.homeManager.onepassword = {
    osConfig,
    lib,
    ...
  }: {
    # not pkgs._1password-gui: the nixos module's package bakes in polkitPolicyOwners,
    # which browser integration needs
    my.autostart.apps.onepassword = {
      exec = "${lib.getExe' osConfig.programs._1password-gui.package "1password"} --silent";
      tray = true;
    };
  };
}
