{
  inputs = {
    # package sets
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    # x86_64-darwin pin: unstable dropped the platform, 26.05 keeps it until end of 2026
    nixpkgs-darwin.url = "github:nixos/nixpkgs?ref=nixpkgs-26.05-darwin";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-xr = {
      url = "github:nix-community/nixpkgs-xr";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # x86_64-darwin pin: later revs drop the platform and the overlay indexes
    # systemPlatform.${system} unguarded
    nix-vscode-extensions-darwin = {
      url = "github:nix-community/nix-vscode-extensions?rev=1c7bb95446387973178363916a51b14515fa5ee4";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };
    tetra-nurpkgs = {
      url = "github:tetra-fox/nurpkgs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # flake tools
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    haumea = {
      url = "github:nix-community/haumea";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    easy-hosts.url = "github:tgirlcloud/easy-hosts";
    import-tree.url = "github:denful/import-tree";

    # infra
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-darwin = {
      # release branch matching the nixpkgs-darwin pin; nix-darwin asserts they agree
      url = "github:nix-darwin/nix-darwin?ref=nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };
    colmena = {
      url = "github:zhaofengli/colmena";
      # darwin pin: the devshell pulls colmena on x86_64-darwin. the CLI and makeHive
      # (flake/colmena.nix) must come from one input, so it isn't split per platform
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      # release tag, as upstream recommends over main
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-secrets.url = "git+ssh://git@github.com/tetra-fox/nix-secrets.git";
    vpn-confinement.url = "github:Maroka-chan/VPN-Confinement";
    asterix = {
      url = "github:tetra-fox/asterix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-topology = {
      url = "github:oddlama/nix-topology";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # theming
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    apple-fonts.url = "github:Lyndeno/apple-fonts.nix";

    # programs
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    quickshell = {
      url = "git+https://git.outfoxxed.me/outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    activated = {
      url = "github:tetra-fox/activated";
      inputs.ci.inputs.nixpkgs.follows = "nixpkgs";
    };
    zsh-patina = {
      url = "github:michel-kraemer/zsh-patina";
      # only used on 26.05-darwin, which lacks zsh-patina. unstable errors on x86_64-darwin
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };
    yazi = {
      url = "github:sxyazi/yazi";
      # no nixpkgs.follows: yazi.cachix.org is built against yazi's own pinned
      # nixpkgs, following ours changes the derivation hash and misses the cache
    };
    nix-yazi-plugins = {
      url = "github:lordkekz/nix-yazi-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixcord = {
      url = "github:4evy/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nowplaying = {
      url = "github:tetra-fox/nowplaying";
      inputs.ci.inputs.nixpkgs.follows = "nixpkgs";
    };
    reseek = {
      url = "github:reseek-rs/reseek";
      # no nixpkgs.follows: reseek.cachix.org is built against reseek's own pinned nixpkgs,
      # following ours changes the derivation hash and misses the cache
      inputs.home-manager.follows = "home-manager";
    };
    artcraft = {
      url = "github:olafkfreund/nix-craftapps";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # TODO: revert to shibco/ableton-linux once #342 merges
    ableton-linux.url = "github:tetra-fox/ableton-linux/fix/fractional-config-rounding";

    # agent skills
    agent-skills = {
      url = "github:Kyure-A/agent-skills-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mattpocock-skills = {
      url = "github:mattpocock/skills";
      flake = false;
    };
    emilkowalski-skills = {
      url = "github:emilkowalski/skills";
      flake = false;
    };
    ponytail = {
      url = "github:DietrichGebert/ponytail";
      flake = false;
    };
    cloudflare-security-audit = {
      url = "github:cloudflare/security-audit-skill";
      flake = false;
    };
    taste-skill = {
      url = "github:Leonxlnx/taste-skill";
      flake = false;
    };
    unslop-skill = {
      url = "github:heydamir/unslop";
      flake = false;
    };
  };

  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} ({
      legacyModules,
      config,
      ...
    }: let
      inherit (inputs.nixpkgs) lib;
      modules = legacyModules;
      # fleet.<file> is lib/<file>.nix already applied to {lib}
      fleet =
        inputs.haumea.lib.load {
          src = ./lib;
          inputs = {inherit lib;};
        }
        // {
          # the camelCase records lib/caps.nix had, over the registry
          # TODO: delete once every module names its capability as a string
          caps = lib.mapAttrs' (name: _: lib.nameValuePair (lib.toCamelCase name) {inherit name;}) config.fleet.caps;
        };
      # TODO: drop the filter once every legacy face is converted. until then only
      # <name>/<name>.nix files are flake-parts modules
      converted = inputs.import-tree.filter (path: let
        parts = lib.splitString "/" path;
        n = lib.length parts;
      in
        n >= 2 && lib.elemAt parts (n - 1) == "${lib.elemAt parts (n - 2)}.nix");
    in {
      imports = [
        inputs.flake-parts.flakeModules.modules
        inputs.easy-hosts.flakeModule
        ./flake/compat.nix
        (converted ./modules)
      ];

      _module.args.fleet = fleet;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      easy-hosts = import ./flake/hosts.nix {inherit lib inputs fleet modules;};

      flake = {
        topology = import ./flake/topology.nix {inherit lib inputs;};
        inherit (import ./flake/colmena.nix {inherit lib inputs fleet;}) colmena colmenaHive;
      };

      perSystem = {
        inputs',
        pkgs,
        system,
        ...
      }: {
        # flake-parts defaults pkgs to inputs.nixpkgs, which throws on x86_64-darwin
        _module.args.pkgs =
          if system == "x86_64-darwin"
          then inputs.nixpkgs-darwin.legacyPackages.${system}
          else inputs.nixpkgs.legacyPackages.${system};

        formatter = pkgs.alejandra;

        # vm tests need kvm
        checks = lib.mkIf (system == "x86_64-linux") (import ./tests {
          inherit pkgs inputs modules fleet;
        });
        # not inputs': nurpkgs has no x86_64-darwin output and the throwing accessor
        # breaks every `nix <cmd> .#...` on the mac
        packages = inputs.tetra-nurpkgs.packages.${system} or {};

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
    });
}
