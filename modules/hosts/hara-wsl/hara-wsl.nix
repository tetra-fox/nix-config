{config, ...}: let
  inherit (config.flake.modules) nixos homeManager;
in {
  # nixos-wsl guest on hara's windows install
  easy-hosts.hosts.hara-wsl.modules = [
    ({
      config,
      pkgs,
      ...
    }: {
      imports = [nixos.workstation-wsl];

      home-manager.users.${config.lab.user}.imports = [(import ./_home.nix {inherit homeManager;})];

      # the 3090, through the windows driver
      services.ollama.package = pkgs.ollama-cuda;

      # paws off!
      system.stateVersion = "27.05";
    })
  ];
}
