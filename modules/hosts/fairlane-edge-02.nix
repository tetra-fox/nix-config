{hostBases, ...}: {
  easy-hosts.hosts.fairlane-edge-02.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site = {
          hostOctet = 151;
          proxmoxParent = "plush";
        };
      };
    }
  ];
}
