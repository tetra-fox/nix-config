{hostBases, ...}: {
  # no authentik at fairlane, so grafana keeps its own login
  easy-hosts.hosts.fairlane-mon-01.modules = [
    {
      imports = [
        hostBases.mon-host
      ];

      lab = {
        site = {
          hostOctet = 140;
          proxmoxParent = "pooltoy";
        };
      };
    }
  ];
}
