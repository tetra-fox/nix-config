{
  flake.modules.nixos.avahi = {
    config,
    lib,
    ...
  }: let
    cfg = config.lab.avahi;
  in {
    options.lab.avahi.publish = lib.mkEnableOption "announcing this host's name and services over mDNS";

    config.services.avahi = {
      enable = true;
      openFirewall = true;
      nssmdns4 = true;
      # avahi announces every interface's addresses by default, so a host on the internal vlan would
      # hand LAN clients its unroutable internal address for <host>.local
      settings.server.deny-interfaces = lib.mkIf (config.lab.site.internalIp != null) [config.lab.site.internalInterface];
      publish = lib.mkIf cfg.publish {
        enable = true;
        addresses = true;
        workstation = true;
        domain = true;
        hinfo = true;
        userServices = true;
      };
    };
  };
}
