{pkgs, ...}: {
  programs.vscodium.profiles.default = {
    extensions =
      # the open-vsx index is stuck on a build that needs a newer vscodium
      (with pkgs.vscode-marketplace; [
        rust-lang.rust-analyzer
      ])
      ++ [
        # nix-vscode-extensions pins vscode-lldb to an unbuildable version.
        # nixpkgs' build is wrapped properly
        pkgs.vscode-extensions.vadimcn.vscode-lldb
      ];
    userSettings = {
      "rust-analyzer.server.path" = "${pkgs.rust-analyzer}/bin/rust-analyzer";
      "[rust]" = {
        "editor.defaultFormatter" = "rust-lang.rust-analyzer";
      };
      "lldb.library" = "${pkgs.lldb}/lib/liblldb.so";
    };
  };
}
