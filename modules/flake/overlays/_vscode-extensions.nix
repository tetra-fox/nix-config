# the newest release of an extension can need a newer editor than nixpkgs has, and vscodium refuses to
# load it. these sets hold the newest release the packaged vscodium accepts
final: _prev: {
  inherit (final.forVSCodeVersion final.vscodium.version) open-vsx vscode-marketplace;
}
