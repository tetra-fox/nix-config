# nixos-only: darwin evals don't carry nixosConfigurations
{
  fleet,
  caps,
}: {
  config,
  nixosConfigurations,
  ...
}: {
  _module.args.topo = fleet.topology {
    inherit nixosConfigurations caps;
    hostName = config.networking.hostName;
  };
}
