# class-agnostic where _contract.nix is nixos-only. darwin hosts and the home-manager ssh client read these too
{lib, ...}: {
  options.lab = {
    user = lib.mkOption {
      type = lib.types.str;
      description = "login of the human account the profiles and home-manager configure on this host";
      example = "admin";
    };

    fleet = {
      user = lib.mkOption {
        type = lib.types.str;
        description = "login of the admin account on every fleet server";
        example = "admin";
      };

      sites = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        description = "every site's public domain, keyed by the site prefix of its <site>-<role>-NN hosts";
        example = {
          mesa = "mesa.tetra.cool";
          fairlane = "fairlane.tetra.cool";
        };
      };
    };
  };
}
