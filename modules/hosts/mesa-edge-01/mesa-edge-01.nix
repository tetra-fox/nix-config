{hostBases, ...}: {
  easy-hosts.hosts.mesa-edge-01.modules = [
    {
      imports = [hostBases.edge-host];

      lab = {
        site.hostIp = "192.168.10.150";
        site.internalIp = "10.10.0.150";
      };
    }
  ];
}
