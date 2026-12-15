# what every real nixos host gets that the contract and features write into, on a test node. the
# nodes are the fleet: the engine finds peers by networking.hostName, so a node outside the
# test's site prefix is never a member
{
  inputs,
  nixos,
  generic,
}: {
  config,
  lib,
  nodes,
  ...
}: {
  imports = [
    inputs.nix-topology.nixosModules.default
    inputs.impermanence.nixosModules.impermanence
    nixos.fleet
    generic.accounts
    ./_mock-sops.nix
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
    _module.args.nixosConfigurations = lib.mapAttrs' (_: node: lib.nameValuePair node.networking.hostName {config = node;}) nodes;

    systemd.tmpfiles.rules = lib.mkIf (config.lab.site.dataDir != null) [
      "d ${config.lab.site.dataDir} 0755 root ${config.lab.site.dataDirGroup} -"
    ];
  };
}
