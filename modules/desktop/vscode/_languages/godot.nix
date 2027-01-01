{pkgs, ...}: {
  programs.vscodium.profiles.default = {
    extensions = with pkgs.open-vsx; [
      geequlim.godot-tools
    ];
    userSettings = {
      # pkgs.godot lags behind the newest 4.x, and an older editor can't open a newer project
      "godotTools.editorPath.godot4" = "${pkgs.godot_4_8}/bin/godot";
      # the gdscript language server only exists inside the editor, so run a hidden one
      "godotTools.lsp.headless" = true;
    };
  };
}
