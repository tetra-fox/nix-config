{inputs, ...}: {
  flake.modules = {
    homeManager.yazi = {
      pkgs,
      lib,
      ...
    }: {
      programs.yazi = {
        enable = true;
        package = inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.default;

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

    generic.yazi = {
      nix.settings = {
        substituters = [
          "https://yazi.cachix.org"
        ];
        trusted-public-keys = [
          "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
        ];
      };
    };
  };
}
