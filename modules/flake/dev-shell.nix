{
  perSystem = {
    inputs',
    pkgs,
    self',
    ...
  }: {
    formatter = pkgs.alejandra;

    devShells = {
      # what the justfile's gate recipes run. ci.yml enters this one, since colmena in the
      # default shell builds from source
      ci = pkgs.mkShell {
        packages = [
          pkgs.just
          pkgs.statix
          pkgs.deadnix
          pkgs.alejandra
        ];
      };

      default = pkgs.mkShell {
        inputsFrom = [self'.devShells.ci];
        packages = [
          inputs'.colmena.packages.colmena
          pkgs.nixos-anywhere
          pkgs.sops
          pkgs.age
          pkgs.ssh-to-age
        ];
      };
    };
  };
}
