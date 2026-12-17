# the contract every host gets: the options features exchange facts through, the topo lookup
# over them, and the capability registry both check names against
{
  config,
  lib,
  fleet,
  ...
}: let
  inherit (config.fleet) caps;
in {
  imports = [
    ./_isolation.nix
  ];

  options.fleet.caps = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule {
      options.description = lib.mkOption {
        type = lib.types.str;
        description = "what a host providing this capability serves";
      };
    });
    default = {};
    description = ''
      every capability a host can provide, keyed by name

      the feature that provides one declares it. a name missing here fails eval wherever it is
      provided or looked up.
    '';
  };

  config.flake.modules = {
    nixos.fleet.imports = [
      (lib.modules.importApply ./_contract.nix {inherit caps;})
      (lib.modules.importApply ./_topo.nix {inherit fleet caps;})
      (lib.modules.importApply ./_route-firewall.nix {inherit fleet;})
      (lib.modules.importApply ./_exporter-firewall.nix {inherit fleet;})
      ./_vrrp.nix
    ];

    homeManager.fleet = ./_home.nix;

    generic.accounts = ./_accounts.nix;
  };
}
