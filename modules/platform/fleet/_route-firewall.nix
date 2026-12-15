{fleet}: {
  config,
  lib,
  topo,
  ...
}: let
  edge = topo.provider "edge";
  ports = lib.unique (map (r: r.port) (lib.filter (r: r.openFirewall) config.lab.topology.routes));
in {
  networking.firewall.extraInputRules = lib.mkIf (ports != [] && edge.ips != []) (
    fleet.allow-from edge.ips ports
  );
}
