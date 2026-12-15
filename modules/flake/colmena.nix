# colmena hive built from the easy-hosts nixos configs
{
  lib,
  inputs,
  fleet,
  ...
}: let
  cfgs = inputs.self.nixosConfigurations;
  deployable = lib.filterAttrs (_: c: (c.config.lab.site.hostIp or null) != null) cfgs;

  mkNode = name: c: {
    deployment = {
      # by name, never hostIp: the sites share one address layout, so an IP target reaches the
      # other site's box with the same address whenever the deploy runs from the wrong LAN
      targetHost = "${name}.${c.config.lab.site.domain}";
      targetUser = c.config.lab.user;
      tags = [(fleet.site-prefix name)];
      # the default, stated because targets are too small to build (edges are 1 core / 900M).
      # the deploy host must build x86_64-linux, see the nix feature's darwin class
      buildOnTarget = false;
    };
    # the host's own module list, so colmena's eval matches nixosConfigurations
    imports = c._module.args.modules;
  };

  colmena =
    {
      meta = {
        # colmena evaluates every node with this set's lib and mkBefore's its overlays and config
        # into each node. no overlays or config, since the hosts set their own. the flake's lib,
        # not the one `import` gives, carries the version label nixosSystem stamps on the system
        nixpkgs = import inputs.nixpkgs {system = "x86_64-linux";} // {inherit (inputs.nixpkgs) lib;};
        nodeSpecialArgs = lib.mapAttrs (_: c: c._module.specialArgs) deployable;
      };
    }
    // lib.mapAttrs mkNode deployable;
in {
  flake = {
    inherit colmena;
    colmenaHive = inputs.colmena.lib.makeHive colmena;
  };
}
