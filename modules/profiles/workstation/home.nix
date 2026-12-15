{
  modules,
  pkgs,
  inputs,
  ...
}: let
  # obsidian's git plugin runs the vault's sops clean/smudge filter with obsidian's PATH
  obsidian-with-sops = pkgs.symlinkJoin {
    name = "obsidian-with-sops";
    paths = [pkgs.obsidian];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/obsidian \
        --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.sops pkgs.age]}
    '';
  };

  # TODO: remove when gtk3 stops mixing shm and egl commits on one surface
  orca-slicer-no-dmabuf = pkgs.symlinkJoin {
    name = "orca-slicer-no-dmabuf";
    paths = [pkgs.orca-slicer];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/orca-slicer \
        --set WEBKIT_DISABLE_DMABUF_RENDERER 1
    '';
  };
in {
  imports = [
    ./home-common.nix

    modules.desktop.fonts.home
    modules.desktop.vscode.home

    modules.desktop.zen-browser.home
    modules.cli.kitty.home
    modules.desktop.obs-studio.home
    modules.desktop.udiskie.home
    modules.desktop.discord.home
    modules.desktop.telegram.home
    modules.desktop.signal.home
    modules.desktop.vicinae.home
    modules.desktop.artcraft.home
  ];

  my = {
    ssh.opVaults = ["Private" "mesa" "homelab_DTW"];

    # set here so the browser module works without the private nix-secrets input
    zen-browser.bookmarks = inputs.nix-secrets.lib.firefox-bookmarks;
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  home.packages = with pkgs; [
    ungoogled-chromium

    cinny-desktop

    vlc
    qview
    picard
    strawberry

    kicad
    freecad
    orca-slicer-no-dmabuf

    onlyoffice-desktopeditors
    obsidian-with-sops

    parsec-bin

    qbittorrent

    vulkan-tools
    imhex

    gcc
    gnumake

    alcom
    unityhub

    davinci-resolve

    dbeaver-bin
    lldb
  ];
}
