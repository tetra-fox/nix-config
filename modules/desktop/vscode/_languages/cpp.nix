{pkgs, ...}: {
  programs.vscodium.profiles.default = {
    extensions = with pkgs.open-vsx; [
      llvm-vs-code-extensions.vscode-clangd
      ms-vscode.cmake-tools
    ];
    userSettings = {
      "clangd.path" = "${pkgs.clang-tools}/bin/clangd";
      # the default restyles any project without a .clang-format to llvm style on save
      "clangd.arguments" = ["--fallback-style=none"];
      "[c]" = {
        "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
      };
      "[cpp]" = {
        "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
      };
    };
  };
}
