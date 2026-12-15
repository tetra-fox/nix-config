{inputs, ...}: {
  flake.modules = {
    homeManager.yazi = {
      pkgs,
      lib,
      ...
    }: {
      programs.yazi = {
        enable = true;
        # yazi's flake pins its own nixpkgs, which no longer evaluates on x86_64-darwin.
        # darwin falls back to the module default, pkgs.yazi from the 26.05-darwin pin
        package = lib.mkIf pkgs.stdenv.hostPlatform.isLinux inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.default;

        plugins =
          {
            inherit
              (pkgs.yaziPlugins)
              mount
              chmod
              clipboard
              compress
              diff
              drag
              duckdb
              dupes
              git
              glow
              mediainfo
              nav-parent-panel
              ouch
              restore
              rich-preview
              starship
              sudo
              ;
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            inherit
              (pkgs.yaziPlugins)
              recycle-bin
              wl-clipboard
              ;
          };
      };
    };

    # only linux takes yazi from its flake. darwin's nixpkgs yazi comes from cache.nixos.org
    generic.yazi = {
      lib,
      pkgs,
      ...
    }: {
      nix = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        settings = {
          substituters = [
            "https://yazi.cachix.org"
          ];
          trusted-public-keys = [
            "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
          ];
        };
      };
    };
  };
}
