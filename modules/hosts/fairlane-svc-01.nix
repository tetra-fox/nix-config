{hostBases, ...}: {
  easy-hosts.hosts.fairlane-svc-01.modules = [
    ({config, ...}: {
      imports = [
        hostBases.arr-host
      ];

      lab = {
        # baked into the arr DBs, changing it marks every item missing
        storage.mounts.media.mountpoint = "/mnt/media";

        site = {
          hostIp = "192.168.10.130";
          internalIp = "10.10.0.130";
          proxmoxParent = "pooltoy";
        };

        arrStack = {
          # AirVPN's forwarded port, same account as mesa
          torrentingPort = 42924;
          sabnzbdHostWhitelist = ["sabnzbd.${config.lab.site.domain}"];
        };
      };
    })
  ];
}
