# here, not in monitoring, so an exporter is reachable on a host that only registers it
{fleet}: {
  config,
  lib,
  topo,
  ...
}: let
  hn = config.networking.hostName;
  servers = lib.filter (p: p.host != hn && p.ip != null) (topo.provider "monitoring").each;
  ports = map (e: e.port) config.lab.monitoring.exporters;
in {
  networking.firewall.extraInputRules = lib.mkIf (topo.multiHost && ports != []) (
    fleet.allow-from (map (p: p.ip) servers) ports
  );
}
