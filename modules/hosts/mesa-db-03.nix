{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-03.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site = {
          hostIp = "192.168.10.112";
          internalIp = "10.10.0.112";
          proxmoxParent = "bickle";
        };
      };
    }
  ];
}
