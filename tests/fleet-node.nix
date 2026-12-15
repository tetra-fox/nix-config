# hostNames maps python-safe node attrs to fleet hostnames, so the engine sees the nodes as a fleet
{
  hostNames,
  inputs,
}: {
  config,
  lib,
  modules,
  nodes,
  ...
}: {
  # the input modules every real nixos host gets, which the contract and features write into
  imports = [
    inputs.nix-topology.nixosModules.default
    inputs.impermanence.nixosModules.impermanence
    modules.platform.fleet.system
    ./mock-sops.nix
  ];

  config = {
    networking = {
      # extraInputRules only exists in the nftables backend. on iptables the route firewall
      # and vrrp rules eval fine and never reach the ruleset
      nftables.enable = true;
      # matches sites/_common.nix, keepalived's vip has to hold up under networkd
      useNetworkd = true;

      # sites/_common.nix's addressing, minus mtu and gateway
      interfaces.eth1.ipv4.addresses =
        map (address: {
          inherit address;
          prefixLength = 24;
        })
        (lib.filter (a: a != null) (lib.unique [config.lab.site.hostIp config.lab.site.internalIp]));
    };

    # production gets this from inputs.self.nixosConfigurations
    _module.args.nixosConfigurations =
      lib.mapAttrs' (attr: hostname: lib.nameValuePair hostname {config = nodes.${attr};})
      hostNames;

    systemd.tmpfiles.rules = lib.mkIf (config.lab.site.dataDir != null) [
      "d ${config.lab.site.dataDir} 0755 root ${config.lab.site.dataDirGroup} -"
    ];
  };
}
