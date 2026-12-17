{hostBases, ...}: {
  easy-hosts.hosts.mesa-mon-01.modules = [
    {
      imports = [
        hostBases.mon-host
        ./_monitoring.nix
      ];

      lab = {
        site.hostOctet = 140;
      };
    }
  ];
}
