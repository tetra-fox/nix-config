# zone data lives in the site's site-<site>-dns module
{
  nixos,
  siteDomains,
  siteIds,
}: {
  config,
  lib,
  ...
}: let
  resolverOf = siteId: "10.${toString siteId}.${toString config.lab.net.vlans.server}.53";
in {
  imports = [nixos.server];

  # the router forwards to this host, resolving through it would loop
  networking.nameservers = lib.mkForce ["127.0.0.1"];

  lab.bind = {
    enable = true;
    ha = {
      enable = true;
      vip = resolverOf config.lab.net.siteId;
    };

    # the public wildcard answers for another site's hosts with that site's wan address
    peerZones =
      lib.mapAttrs' (site: domain: lib.nameValuePair domain (resolverOf siteIds.${site}))
      (lib.filterAttrs (_: domain: domain != config.lab.site.domain) siteDomains);
  };

  system.stateVersion = "26.11";
}
