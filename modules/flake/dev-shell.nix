{
  perSystem = {
    inputs',
    pkgs,
    ...
  }: {
    formatter = pkgs.alejandra;

    devShells.default = pkgs.mkShell {
      packages = [
        inputs'.colmena.packages.colmena
        pkgs.nixos-anywhere
        pkgs.sops
        pkgs.age
        pkgs.ssh-to-age
        # ci pulls these via --inputs-from (ci.yml)
        pkgs.just
        pkgs.statix
        pkgs.deadnix
        pkgs.alejandra
      ];
    };
  };
}
