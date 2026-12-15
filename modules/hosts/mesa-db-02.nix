{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-02.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site.hostIp = "192.168.10.111";
        site.internalIp = "10.10.0.111";
      };
    }
  ];
}
