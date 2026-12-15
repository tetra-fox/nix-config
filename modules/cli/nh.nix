{
  flake.modules = {
    nixos.nh = {lib, ...}: {
      programs.nh = {
        enable = true;
        # replaces nix.gc, nixpkgs warns when both run. the timer is persistent. see SCHEDULE.md
        clean = {
          enable = true;
          dates = lib.mkDefault "Mon 12:00";
          extraArgs = lib.mkDefault "--keep-since 7d";
        };
      };
    };

    # where the checkout lives on a workstation. servers have none, they're deployed to
    homeManager.nh = {config, ...}: {
      home.sessionVariables.NH_FLAKE = "${config.home.homeDirectory}/Documents/git/nix-config";
    };

    # nix-darwin has no programs.nh module. darwin gc stays on nix.gc, which the nix feature sets
    darwin.nh = {pkgs, ...}: {
      environment.systemPackages = [pkgs.nh];
    };
  };
}
