# nixos-wsl guest on hara's windows install
{
  config,
  modules,
  pkgs,
  ...
}: {
  imports = [modules.profiles.workstation.wsl];

  home-manager.users.${config.lab.user}.imports = [./home];

  # the 3090, through the windows driver
  services.ollama.package = pkgs.ollama-cuda;

  # paws off!
  system.stateVersion = "27.05";
}
