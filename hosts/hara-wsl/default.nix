# nixos-wsl guest on hara's windows install
{
  modules,
  pkgs,
  username,
  ...
}: {
  imports = [modules.profiles.workstation.wsl];

  home-manager.users.${username}.imports = [./home];

  # the 3090, through the windows driver
  services.ollama.package = pkgs.ollama-cuda;

  # paws off!
  system.stateVersion = "27.05";
}
