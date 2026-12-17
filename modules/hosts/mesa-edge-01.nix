{hostBases, ...}: {
  easy-hosts.hosts.mesa-edge-01.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site.hostOctet = 150;
      };
    }
  ];
}
