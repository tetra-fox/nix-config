{hostBases, ...}: {
  # no authentik at fairlane, so grafana keeps its own login
  easy-hosts.hosts.fairlane-mon-01.modules = [
    {
      imports = [
        hostBases.mon-host
      ];

      lab = {
        site = {
          hostIp = "192.168.10.140";
          internalIp = "10.10.0.140";
          proxmoxParent = "pooltoy";
        };
      };
    }
  ];
}
