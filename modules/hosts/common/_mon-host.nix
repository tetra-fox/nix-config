{nixos}: {
  imports = [
    nixos.server
    nixos.monitoring-unifi
  ];

  lab.monitoring = {
    server.enable = true;

    # both sites' routers run a unifi controller
    unifi.enable = true;
  };

  system.stateVersion = "26.11";
}
