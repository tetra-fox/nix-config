{inputs, ...}: {
  perSystem = {system, ...}: {
    # not inputs': nurpkgs has no x86_64-darwin output and the throwing accessor
    # breaks every `nix <cmd> .#...` on the mac
    packages = inputs.tetra-nurpkgs.packages.${system} or {};
  };
}
