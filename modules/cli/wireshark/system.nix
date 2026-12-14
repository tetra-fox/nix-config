{config, ...}: {
  programs.wireshark = {
    enable = true;
    dumpcap.enable = true;
    usbmon.enable = true;
  };

  users.users.${config.lab.user}.extraGroups = ["wireshark"];
}
