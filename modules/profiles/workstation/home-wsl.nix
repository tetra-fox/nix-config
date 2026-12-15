# the cli home under wsl. the editor and fonts live on the windows side
{
  lib,
  modules,
  pkgs,
  ...
}: {
  imports = [
    ./home-common.nix

    modules.cli.opencode.home
  ];

  # redhat.java finds the jdk through JAVA_HOME
  programs.java = {
    enable = true;
    package = pkgs.javaPackages.compiler.temurin-bin.jdk-25;
  };

  home.packages = with pkgs; [
    gcc
    gnumake
    lldb
    gdb

    # the tools modules/desktop/vscode/languages point the editor at by store path. the
    # windows editor can't follow a path that moves on every rebuild, so it finds them on PATH
    actionlint
    caddy
    delve
    deno
    go
    gofumpt
    golangci-lint
    gopls
    just-lsp
    kdl-lsp
    lua-language-server
    nixd
    pyrefly
    ruff
    # over rustup's proxy of the same name, which needs the component added per toolchain
    (lib.hiPrio rust-analyzer)
    shellcheck
    shfmt
    taplo
    wgsl-analyzer
  ];
}
