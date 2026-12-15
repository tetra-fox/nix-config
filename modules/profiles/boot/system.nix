# hosts that bring their own bootloader, which wsl doesn't
{modules, ...}: {
  imports = [
    modules.platform.systemd-boot.system
    modules.platform.lanzaboote.system
  ];
}
