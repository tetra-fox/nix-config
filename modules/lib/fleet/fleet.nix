# the `fleet` module arg: the plain functions flake-parts modules share. the topology engine
# and its fleet-test stay private, consumers reach the engine through fleet.topology
{
  config,
  lib,
  ...
}: {
  _module.args.fleet = {
    allow-from = import ./_allow-from.nix {inherit lib;};
    nfs-exports = import ./_nfs-exports.nix {inherit lib;};
    nixd-settings = import ./_nixd-settings.nix;
    site-prefix = import ./_site-prefix.nix;
    topology = import ./_topology.nix {inherit lib;};

    # `fleet.caps.<camelName>.name` records, which hosts still name capabilities by
    # TODO: delete once every module names its capability as a string
    caps = lib.mapAttrs' (name: _: lib.nameValuePair (lib.toCamelCase name) {inherit name;}) config.fleet.caps;
  };
}
