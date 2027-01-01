{pkgs, ...}: {
  # the editor has to match the project's godot version, so it comes from the project's dev shell
  programs.vscodium.profiles.default.extensions = with pkgs.open-vsx; [
    geequlim.godot-tools
  ];
}
