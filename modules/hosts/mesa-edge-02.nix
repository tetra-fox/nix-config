{hostBases, ...}: {
  easy-hosts.hosts.mesa-edge-02.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site = {
          hostOctet = 151;
          proxmoxParent = "bickle";
        };
      };
    }
  ];
}
