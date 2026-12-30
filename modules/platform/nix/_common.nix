{
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      cores = 0;
      max-jobs = "auto";

      # gc mid-build instead of ENOSPC on the small fleet VMs
      min-free = 536870912;
      max-free = 3221225472;

      # only the nixpkgs entry the flake pins, no fetching the global registry
      flake-registry = "";

      # nix-community serves nixpkgs-xr, sops-install-secrets and the home-manager manual,
      # tetra-fox serves tetra-nurpkgs, reseek serves reseek, colmena serves the dev shell's
      # colmena. both deployers build server closures, so not hara only
      substituters = [
        "https://nix-community.cachix.org"
        "https://tetra-fox.cachix.org"
        "https://reseek.cachix.org"
        "https://colmena.cachix.org"
      ];
      trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "tetra-fox.cachix.org-1:l70MnHbfeZm2unwKH47I42/imLanZMMSxJbqoS0FvEs="
        "reseek.cachix.org-1:R+i08n57zsl+eLJ6mGrCUQfE6LNnlG7Gy2qddw9D+oI="
        "colmena.cachix.org-1:7BzpDnjjH8ki2CT3f6GdOk7QAzPOl+1t3LvTLXqYcSg="
      ];
    };

    # schedules live in the platform files
    optimise.automatic = true;
  };
}
