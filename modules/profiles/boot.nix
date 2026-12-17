{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  # hosts that bring their own bootloader, which wsl doesn't
  flake.modules.nixos.boot = {
    imports = with nixos; [
      systemd-boot
      lanzaboote
    ];
  };
}
