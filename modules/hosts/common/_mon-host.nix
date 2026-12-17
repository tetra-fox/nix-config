{nixos}: {
  imports = with nixos; [
    server
    monitoring-unifi
  ];

  lab.monitoring = {
    server.enable = true;

    # one bot for both sites, from secrets/shared/telegram-*.yaml. a site without it alerts
    # into grafana where nobody looks
    telegram.enable = true;

    # both sites' routers run a unifi controller
    unifi.enable = true;
  };

  system.stateVersion = "26.11";
}
