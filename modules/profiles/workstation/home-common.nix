# shared by home.nix and the darwin hosts
{
  config,
  modules,
  pkgs,
  ...
}: {
  imports = [
    modules.profiles.base.home

    modules.cli.claude-code.home
    modules.cli.direnv.home
    modules.cli.fastfetch.home
    modules.cli.git.home
    modules.cli.helix.home
    modules.cli.nh.home
    modules.cli.sops.home
    modules.cli.ssh.home
    modules.cli.yazi.home
    modules.desktop.fonts.home
    modules.desktop.vscode.home
  ];

  my.git.identity = {
    name = config.home.username;
    email = "me@tetra.cool";
    # the 1password ssh signing key, not shared/keyring/tetra.pub
    signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHseoQ278Qrc45S8MUE8vwXnmdxd8OiWXViK0yHYYELz";
  };

  home.packages = with pkgs; [
    rustup
    pnpm
    nodejs
    python3
    sqlite
    gh
    alejandra
    ffmpeg
    yt-dlp
  ];
}
