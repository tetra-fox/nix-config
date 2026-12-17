# zone data lives in the site's site-<site>-dns module
{nixos}: {
  config,
  lib,
  ...
}: {
  imports = [nixos.server];

  # the router forwards to this host, resolving through it would loop
  networking.nameservers = lib.mkForce ["127.0.0.1"];

  lab.bind = {
    enable = true;
    ha = {
      enable = true;
      vip = "${config.lab.net.serverPrefix}.53";
    };
  };

  system.stateVersion = "26.11";
}
