{inputs, ...}: {
  flake.modules.homeManager.yip = {
    pkgs,
    lib,
    ...
  }: let
    package = inputs.yip.packages.${pkgs.stdenv.hostPlatform.system}.yip;
    yip = lib.getExe package;
  in {
    home.packages = [package];

    my.defaultApps = {
      captureRegion = "${yip} -i -c";
      # a script, since plasma's hotkey desktop entries read the strftime % as field codes.
      # yip expands the strftime codes itself
      recordRegion = "${pkgs.writeShellScript "yip-record-region" ''
        exec ${yip} rec --audio -o "$HOME/Pictures/Screenshots/%Y-%m-%d_%H-%M-%S.mp4"
      ''}";
    };

    # keeps the compositor connection and gpu state warm, so the picker opens without a cold start
    my.autostart.apps.yip.exec = "${yip} daemon start";
  };
}
