{fleet}: {
  config,
  lib,
  pkgs,
  ...
}: let
  dataDir = "${config.lab.site.dataDir}/asf";

  # plugin api breaks across asf majors and UpdateChannel = 0 stops asf updating it, so bump with asf
  freePackages = pkgs.fetchzip {
    url = "https://github.com/Citrinate/FreePackages/releases/download/1.7.2.4/FreePackages.zip";
    hash = "sha256-TQ7hDbwzNbTxMi/wx5iOg4+otbybyzPLD0zRxbAKixI=";
    stripRoot = false;
  };
in {
  sops.secrets = lib.genAttrs ["asf/tetra/username" "asf/tetra/password"] (_: {
    owner = "archisteamfarm";
    group = "archisteamfarm";
    restartUnits = ["archisteamfarm.service"];
  });

  services.archisteamfarm = {
    enable = true;
    inherit dataDir;
    web-ui.enable = true;

    settings = {
      Headless = true;
      SteamTokenDumperPluginEnabled = true;
    };

    # KnownNetworks makes the web ui auth-free for that subnet
    ipcSettings = {
      Kestrel = {
        Endpoints.HTTP.Url = "http://${config.lab.site.hostIp}:1242";
        KnownNetworks = [
          config.lab.net.trustedCidr
        ];
      };
    };
  };

  # the asf module has no usernameFile, so the whole bot json goes through sops
  sops.templates."asf-tetra.json" = {
    content = builtins.toJSON {
      Enabled = true;
      GamesPlayedWhileIdle = [250820];
      OnlineStatus = 0;
      RemoteCommunication = 0;
      SteamLogin = config.sops.placeholder."asf/tetra/username";
      SteamPassword = config.sops.placeholder."asf/tetra/password";
      EnableFreePackages = true;
      FreePackagesFilters = [
        {
          IgnoredTypes = [];
          PlaytestMode = 3;
        }
      ];
      FreePackagesLimit = 30;
      PauseFreePackagesWhilePlaying = true;
    };
    path = "${dataDir}/config/tetra.json";
    owner = "archisteamfarm";
    group = "archisteamfarm";
    mode = "0400";
  };

  # asf derives StateDirectory from basename(dataDir), which leaves a stray /var/lib/asf.
  # ReadWritePaths lets the pre-start cp of ASF.json into dataDir succeed
  systemd.services.archisteamfarm.serviceConfig = {
    StateDirectory = lib.mkForce "mesa/asf";
    ReadWritePaths = [dataDir];
  };

  systemd.tmpfiles.settings.asf-plugins."${dataDir}/plugins/FreePackages"."L+".argument = "${freePackages}";

  # match KnownNetworks, there's no IPCPassword behind asf's own subnet check
  networking.firewall.extraInputRules = fleet.allow-from [config.lab.net.trustedCidr] [1242];
}
