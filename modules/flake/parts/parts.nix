# the flake-parts frame: the module classes, the host builder, the systems and their pkgs
{inputs, ...}: {
  imports = [
    inputs.flake-parts.flakeModules.modules
    inputs.easy-hosts.flakeModule
  ];

  systems = [
    "x86_64-linux"
    "aarch64-linux"
    "x86_64-darwin"
    "aarch64-darwin"
  ];

  perSystem = {system, ...}: {
    # flake-parts defaults pkgs to inputs.nixpkgs, which throws on x86_64-darwin
    _module.args.pkgs =
      if system == "x86_64-darwin"
      then inputs.nixpkgs-darwin.legacyPackages.${system}
      else inputs.nixpkgs.legacyPackages.${system};
  };
}
