{
  fleet,
  hostBases,
  ...
}: {
  easy-hosts.hosts.fairlane-svc-01.modules = [
    ({
      config,
      pkgs,
      ...
    }: {
      imports = [
        hostBases.arr-host
      ];

      # an sr-iov vf of pooltoy's iris xe (tiger lake). only xe drives a vf, and it needs force_probe
      # on tiger lake. i915 is kept off so it can't claim the device first
      boot.kernelParams = ["xe.force_probe=9a49" "i915.force_probe=!9a49"];

      hardware.graphics = {
        enable = true;
        extraPackages = [
          pkgs.intel-media-driver
          # qsv on gen12 goes through onevpl
          pkgs.vpl-gpu-rt
          # opencl, for tone mapping
          pkgs.intel-compute-runtime
        ];
      };

      services.jellyfin = {
        hardwareAcceleration = {
          enable = true;
          type = "qsv";
          device = "/dev/dri/renderD128";
        };
        # the nix settings are the source of truth, a ui edit is backed up and replaced on restart
        forceEncodingConfig = true;
        transcoding = {
          enableHardwareEncoding = true;
          hardwareDecodingCodecs = {
            h264 = true;
            hevc = true;
            mpeg2 = true;
            vc1 = true;
            vp8 = true;
            vp9 = true;
            av1 = true;
            hevc10bit = true;
            hevcRExt10bit = true;
            hevcRExt12bit = true;
          };
          # tiger lake has no av1 encoder
          hardwareEncodingCodecs = {
            hevc = true;
            av1 = false;
          };
        };
      };

      # the family's apple tvs use jellyfin by ip, so the site's domain never shows up on them
      networking.firewall.extraInputRules =
        fleet.allow-from [config.lab.net.trustedCidr] [config.lab.topology.publish.media.port];

      lab = {
        # baked into the arr DBs, changing it marks every item missing
        storage.mounts.media.mountpoint = "/mnt/media";

        site = {
          hostOctet = 130;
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
