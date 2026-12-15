# real service modules on a fictional site, in VMs. `just vm-test <name>` runs one
{
  config,
  inputs,
  lib,
  ...
}: let
  inherit (config.flake.modules) nixos generic;
  nodeBase = import ./_node-base.nix {inherit inputs nixos generic;};
  tests = {
    edge-vip-failover = ./_edge-vip.nix;
    db-failover = ./_db-failover.nix;
    caddy-middleware = ./_caddy-middleware.nix;
    impermanence = ./_impermanence.nix;
  };
in {
  perSystem = {
    pkgs,
    system,
    ...
  }: {
    # vm tests need kvm
    checks = lib.mkIf (system == "x86_64-linux") (
      lib.mapAttrs (_: test: pkgs.testers.runNixOSTest (import test {inherit nodeBase nixos;})) tests
    );
  };
}
