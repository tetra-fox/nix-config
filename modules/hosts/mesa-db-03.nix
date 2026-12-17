{hostBases, ...}: {
  easy-hosts.hosts.mesa-db-03.modules = [
    {
      imports = [hostBases.mesa-db-ha];

      lab = {
        site = {
          hostOctet = 112;
          proxmoxParent = "bickle";
        };
      };
    }
  ];
}
