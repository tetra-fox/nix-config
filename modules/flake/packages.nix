_: {
  perSystem = {inputs', ...}: {
    inherit (inputs'.tetra-nurpkgs) packages;
  };
}
