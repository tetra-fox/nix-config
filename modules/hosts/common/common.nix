# the easy-hosts wiring every host gets. each host declares itself as easy-hosts.hosts.<name> in its
# own file. a <site>-<role>-NN name makes it a server of that site
{
  config,
  lib,
  inputs,
  fleet,
  ...
}: let
  inherit (config.flake.modules) nixos homeManager generic;

  username = "tetra";
  serverUsername = "admin";

  isServer = name: fleet.site-prefix name != name;

  overlays = lib.attrValues config.flake.overlays;

  # input modules whose options modules all over the fleet write. one-feature input modules
  # are imported by that feature's module instead
  classModules = {
    nixos = [
      inputs.home-manager.nixosModules.home-manager
      inputs.sops-nix.nixosModules.sops
      # topology.nix reads topology.self off every nixos host
      inputs.nix-topology.nixosModules.default
      # features list their own state in environment.persistence.main
      inputs.impermanence.nixosModules.impermanence
      nixos.fleet
    ];
    darwin = [inputs.home-manager.darwinModules.home-manager];
  };
in {
  options = {
    fleet = {
      siteDomains = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {};
        description = "every site's public domain, keyed by site. each site module sets its own";
      };

      siteIds = lib.mkOption {
        type = lib.types.attrsOf lib.types.int;
        default = {};
        description = "every site's lab.net.siteId, keyed by site, for a host that has to address another site";
      };
    };

    # a server's site and admin login follow from its name
    easy-hosts.hosts = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        config = lib.mkIf (isServer name) {
          tags = [(fleet.site-prefix name)];
          modules = [{lab.user = serverUsername;}];
        };
      }));
    };
  };

  config = {
    # the bases hosts share. plain imports, not importApply: a module one level deeper reorders
    # list merges, home.packages' collision winners among them
    _module.args.hostBases = {
      arr-host = import ./_arr-host.nix {inherit nixos;};
      dns-host = import ./_dns-host.nix {
        inherit nixos;
        inherit (config.fleet) siteDomains siteIds;
      };
      edge-host = import ./_edge-host.nix {inherit nixos fleet;};
      mesa-db-ha = import ./_mesa-db-ha.nix {inherit nixos;};
      mon-host = import ./_mon-host.nix {inherit nixos;};
      store-host = import ./_store-host.nix {inherit nixos;};
    };

    # provided by every store-host
    fleet.caps.storage.description = "the site's nfs store";

    easy-hosts = {
      # a tag with no site module fails eval
      perTag = tag: {modules = [nixos."site-${tag}"];};

      perClass = class: {modules = classModules.${class};};

      shared = {
        modules = [
          generic.accounts
          {
            lab = {
              user = lib.mkDefault username;
              fleet = {
                user = serverUsername;
                # the ssh client turns these into per-site Host blocks
                sites = config.fleet.siteDomains;
              };
            };
          }
          # not specialArgs, so `self` doesn't leak into home-manager
          {_module.args.nixosConfigurations = inputs.self.nixosConfigurations;}
          {
            nixpkgs.overlays =
              [
                inputs.nix-vscode-extensions.overlays.default
                inputs.quickshell.overlays.default
                inputs.nix-yazi-plugins.overlays.default
                inputs.tetra-nurpkgs.overlays.default
                # the overlay builds from the host's pkgs
                inputs.apple-fonts.overlays.default
                # the mac's zen addons come from nur.repos.rycee too
                inputs.nur.overlays.default
              ]
              ++ overlays;
          }
          ({pkgs, ...}: {
            home-manager = {
              sharedModules = [homeManager.fleet];
              extraSpecialArgs = {inherit inputs;};
              useGlobalPkgs = true;
              useUserPackages = true;
              # a fixed suffix aborts the whole activation once that backup exists
              backupCommand = pkgs.writeShellScript "hm-backup" ''
                ${pkgs.coreutils}/bin/mv -- "$1" "$1.$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S).bak"
              '';
            };
          })
        ];
      };
    };
  };
}
