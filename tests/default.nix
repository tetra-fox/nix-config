# real service modules on a fictional site, in VMs. `just vm-test <name>` runs one
{
  pkgs,
  inputs,
  modules,
  fleet,
}: let
  deps = {inherit inputs modules fleet;};
in {
  edge-vip-failover = pkgs.testers.runNixOSTest (import ./edge-vip.nix deps);
  db-failover = pkgs.testers.runNixOSTest (import ./db-failover.nix deps);
  caddy-middleware = pkgs.testers.runNixOSTest (import ./caddy-middleware.nix deps);
  impermanence = pkgs.testers.runNixOSTest (import ./impermanence.nix {inherit modules inputs;});
}
