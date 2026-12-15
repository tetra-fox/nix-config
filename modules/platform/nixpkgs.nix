{
  flake.modules.generic.nixpkgs = {pkgs, ...}: {
    nixpkgs = {
      config = {
        allowUnfree = true;
      };
      overlays = [
        (_final: prev: {
          inherit
            (prev.lixPackageSets.stable)
            nixpkgs-review
            nix-eval-jobs
            nix-fast-build
            colmena
            ;
        })
      ];
    };

    nix.package = pkgs.lixPackageSets.stable.lix;
  };
}
