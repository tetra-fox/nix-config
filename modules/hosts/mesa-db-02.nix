{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-02.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site.hostOctet = 111;
      };
    }
  ];
}
