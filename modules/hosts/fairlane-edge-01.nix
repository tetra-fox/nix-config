{hostBases, ...}: {
  easy-hosts.hosts.fairlane-edge-01.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site = {
          hostOctet = 150;
          proxmoxParent = "pooltoy";
        };
      };
    }
  ];
}
