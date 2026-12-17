# isolation-<name>: each flake.modules.nixos.<name> evaluated alone on a host that has only what
# every host gets (shared and per-class modules, so the contract, overlays and input modules).
# a feature that leans on another feature's options or imports fails here, not on the first
# host that stops importing that other feature. forces the toplevel's drvPath, builds nothing
{
  config,
  lib,
  inputs,
  withSystem,
  ...
}: let
  hosts = config.easy-hosts;

  # easy-hosts' own host builder, so the fixture gets the args and defaults a real host does.
  # easy-hosts exports only its flakeModule, and an easy-hosts.hosts entry would make the fixture
  # a nixosConfigurations output that ci, colmena and the gate pick up. lib.nix is the file that
  # module builds hosts with
  inherit (import "${inputs.easy-hosts}/lib.nix" {inherit lib inputs withSystem;}) mkHost;

  hostSystem = "x86_64-linux";
  hostName = "fixture-node-01";

  # stands in for the site file and the profiles: a site, a user, a root and no bootloader
  fixture = {config, ...}: {
    lab.site = {
      hostIp = "10.0.0.10";
      internalIp = "10.1.0.10";
      # the site-wide facts are stand-ins that a site module under check replaces
      internalCidr = lib.mkDefault "10.1.0.0/24";
      dataDir = lib.mkDefault "/var/lib/fixture";
      domain = lib.mkDefault "fixture.test";
    };

    users.users.${config.lab.user}.isNormalUser = true;

    # the base profile's policy, on every real host
    nixpkgs.config.allowUnfree = true;

    # a disk layout feature brings its own
    fileSystems."/" = lib.mkDefault {
      device = "none";
      fsType = "tmpfs";
    };
    boot.loader.grub.enable = false;

    # no secrets file exists for the fixture, and nothing decrypts at eval
    sops = {
      defaultSopsFile = "/fixture/secrets.yaml";
      validateSopsFiles = false;
      age.keyFile = "/var/lib/sops-nix/key.txt";
    };

    # the host is a single-host site of its own, topo resolves its own capabilities only
    _module.args.nixosConfigurations = lib.mkForce {${hostName} = {inherit config;};};

    system.stateVersion = "26.11";
  };

  check = pkgs: name: module: let
    host = mkHost {
      system = hostSystem;
      name = hostName;
      class = "nixos";
      path = null;
      inherit (inputs) nixpkgs nix-darwin;
      inherit (hosts) useGlobalPkgs;
      modules =
        hosts.shared.modules
        ++ (hosts.perClass "nixos").modules
        ++ [
          fixture
          module
        ]
        ++ lib.optional (config.fleet.isolation ? ${name}) config.fleet.isolation.${name};
      specialArgs = lib.recursiveUpdate hosts.shared.specialArgs (hosts.perClass "nixos").specialArgs;
    };
  in
    pkgs.writeText "isolation-${name}" (builtins.unsafeDiscardStringContext host.config.system.build.toplevel.drvPath);
in {
  options.fleet.isolation = lib.mkOption {
    type = lib.types.attrsOf lib.types.deferredModule;
    default = {};
    description = ''
      host inputs a feature can't evaluate without and a real site supplies, keyed by the feature's name

      a peer providing a capability and a mount are such inputs. a feature sets its own, so the
      fixture stays free of any one feature's needs.
    '';
  };

  config.perSystem = {
    pkgs,
    system,
    ...
  }: {
    # fleet is the contract, already part of every fixture
    checks = lib.mkIf (system == hostSystem) (
      lib.mapAttrs' (name: module: lib.nameValuePair "isolation-${name}" (check pkgs name module))
      (removeAttrs config.flake.modules.nixos ["fleet"])
    );
  };
}
