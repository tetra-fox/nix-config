# every host applies these through the easy-hosts shared modules
{
  flake.overlays = {
    claude-code = import ./_claude-code.nix;
    dolphin = import ./_dolphin.nix;
    vscode-extensions = import ./_vscode-extensions.nix;
  };
}
