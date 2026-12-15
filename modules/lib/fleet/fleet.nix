# the `fleet` module arg: the plain functions flake-parts modules share. fleet-test stays
# private, it checks the engine from just fleet-test
{lib, ...}: {
  _module.args.fleet = {
    allow-from = import ./_allow-from.nix {inherit lib;};
    nfs-exports = import ./_nfs-exports.nix {inherit lib;};
    nixd-settings = import ./_nixd-settings.nix;
    site-prefix = import ./_site-prefix.nix;
    topology = import ./_engine.nix {inherit lib;};
  };
}
