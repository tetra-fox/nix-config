{hostBases, ...}: {
  easy-hosts.hosts.fairlane-edge-02.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site = {
          hostIp = "192.168.10.151";
          internalIp = "10.10.0.151";
          proxmoxParent = "pooltoy";
        };
      };
    }
  ];
}
