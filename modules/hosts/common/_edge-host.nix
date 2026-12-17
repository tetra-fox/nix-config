# each node has its own ACME certs
{
  nixos,
  fleet,
}: {
  config,
  lib,
  ...
}: let
  site = fleet.site-prefix config.networking.hostName;
in {
  imports = [
    nixos.server

    nixos.caddy
  ];

  lab.caddy.staticTail =
    (import ./_caddy-tails.nix {
      inherit lib;
      inherit (config) lab;
    }).${
      site
    };

  lab.caddy.ha = {
    enable = true;
    vip = "${config.lab.net.serverPrefix}.155";
  };

  system.stateVersion = "26.11";
}
