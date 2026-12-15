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
}
