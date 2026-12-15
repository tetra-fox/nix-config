{hostBases, ...}: {
  easy-hosts.hosts.mesa-mon-01.modules = [
    {
      imports = [
        hostBases.mon-host
        ./_monitoring.nix
      ];

      lab = {
        site.hostIp = "192.168.10.140";
        site.internalIp = "10.10.0.140";
      };
    }
  ];
}
