{
  flake.modules.generic.nixpkgs = {pkgs, ...}: {
    nixpkgs = {
      config = {
        allowUnfree = true;
      };
      overlays = [
        (_final: prev: {
          inherit
            (prev.lixPackageSets.stable)
            nixpkgs-review
            nix-eval-jobs
            nix-fast-build
            colmena
            ;
        })
        # lz4 1.11 dropped LZ4_compress_limitedOutput, which basalt's vendored roslz4 calls.
        # LZ4_compress_default is its documented replacement with the same signature
        # TODO: remove once nixpkgs basalt-monado builds against lz4 1.11. replace-fail errors when the call is gone
        (_final: prev: {
          basalt-monado = prev.basalt-monado.overrideAttrs (old: {
            postPatch =
              (old.postPatch or "")
              + ''
                substituteInPlace thirdparty/ros/ros_comm/utilities/roslz4/src/lz4s.c \
                  --replace-fail LZ4_compress_limitedOutput LZ4_compress_default
              '';
          });
        })
      ];
    };

    nix.package = pkgs.lixPackageSets.stable.lix;
  };
}
