{
  flake.modules.nixos.udiskie = {
    services.udisks2.enable = true;
  };

  flake.modules.homeManager.udiskie = {
    services.udiskie = {
      enable = true;
      tray = "never";
    };
  };
}
