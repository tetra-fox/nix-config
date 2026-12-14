{
  config,
  pkgs,
  ...
}: {
  users.users.${config.lab.user}.shell = pkgs.zsh;

  environment.pathsToLink = ["/share/zsh"];

  programs.zsh.enable = true;
}
