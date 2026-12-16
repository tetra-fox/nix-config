{hostBases, ...}: {
  easy-hosts.hosts.fairlane-edge-01.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site = {
          hostIp = "192.168.10.150";
          internalIp = "10.10.0.150";
          proxmoxParent = "pooltoy";
        };
      };
    }
  ];
}
