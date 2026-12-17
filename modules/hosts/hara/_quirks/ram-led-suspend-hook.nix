{pkgs, ...}: {
  systemd.services.ram-led-suspend-hook = {
    description = "turn the RAM LEDs off for suspend and back on at resume";

    before = ["sleep.target"];
    wantedBy = ["sleep.target"];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = "yes";

      # sleep
      ExecStart = "${pkgs.openrgb}/bin/openrgb --device 'ENE DRAM' --mode Off";

      # wake
      ExecStop = "${pkgs.openrgb}/bin/openrgb --device 'ENE DRAM' --mode Rainbow --speed 0";
    };
  };
}
