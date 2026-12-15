{
  flake.modules.homeManager.signal = {
    lib,
    pkgs,
    ...
  }: {
    home.packages = [pkgs.signal-desktop];

    my.autostart.apps.signal = {
      exec = "${lib.getExe pkgs.signal-desktop} --start-in-tray";
      tray = true;
    };
  };
}
