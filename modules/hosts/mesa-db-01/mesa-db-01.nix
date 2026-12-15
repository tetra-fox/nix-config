{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-01.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site.hostIp = "192.168.10.110";
        site.internalIp = "10.10.0.110";
      };
    }
  ];
}
