{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-01.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site.hostOctet = 110;
      };
    }
  ];
}
