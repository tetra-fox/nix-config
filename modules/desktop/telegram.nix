{
  flake.modules.homeManager.telegram = {
    lib,
    pkgs,
    ...
  }: {
    home.packages = [pkgs.telegram-desktop];

    my.autostart.apps.telegram = {
      exec = "${lib.getExe' pkgs.telegram-desktop "Telegram"} -startintray";
      tray = true;
    };
  };
}
