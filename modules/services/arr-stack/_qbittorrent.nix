{netns}: {
  config,
  pkgs,
  ...
}: let
  siteData = config.lab.site.dataDir;
  cfg = config.lab.arrStack;
  mediaGroup = config.lab.media.group;
  torrents = cfg.torrentsPath;
  hostVethIp = config.vpnNamespaces.${netns}.bridgeAddress;

  autoUnrar = pkgs.writeShellApplication {
    name = "qbittorrent-auto-unrar";
    runtimeInputs = with pkgs; [unrar coreutils findutils];
    text = builtins.readFile ./auto-unrar.sh;
  };
in {
  config = {
    systemd.tmpfiles.rules = [
      "d ${siteData}/qbittorrent 0750 qbittorrent ${mediaGroup} -"
    ];

    # NFS keeps the numeric owner, so the uid has to match on every box that writes the share
    users.users.qbittorrent.uid = 993;

    services.qbittorrent = {
      enable = true;
      group = mediaGroup;
      profileDir = "${siteData}/qbittorrent";
      webuiPort = cfg.lanProxyPorts.qbittorrent;
      inherit (cfg) torrentingPort;
      serverConfig = {
        Application.FileLogger = {
          Age = 1;
          AgeType = 1;
          Backup = true;
          DeleteOld = true;
          Enabled = true;
          MaxSizeBytes = 66560;
          Path = "${siteData}/qbittorrent/qBittorrent/data/logs";
        };

        AutoRun = {
          OnTorrentAdded.Enabled = false;
          OnTorrentAdded.Program = "";
          enabled = true;
          program = ''${autoUnrar}/bin/qbittorrent-auto-unrar "%R"'';
        };

        BitTorrent.Session = {
          ResumeDataStorageType = "Legacy";
          AddTorrentStopped = false;
          AlternativeGlobalDLSpeedLimit = 1024;
          AlternativeGlobalUPSpeedLimit = 1024;
          DHTEnabled = false;
          DefaultSavePath = torrents;
          DisableAutoTMMByDefault = false;
          DisableAutoTMMTriggers = {
            CategorySavePathChanged = false;
            DefaultSavePathChanged = false;
          };
          ExcludedFileNames = "";
          LSDEnabled = false;
          MaxActiveCheckingTorrents = 1;
          MaxActiveTorrents = -1;
          MaxActiveUploads = -1;
          PeXEnabled = false;
          Preallocation = true;
          QueueingSystemEnabled = true;
          ReannounceWhenAddressChanged = true;
          SSL.Port = 59034;
          ShareLimitAction = "Stop";
          Tags = "TD";
          TempPath = "${torrents}/temp";
          TorrentContentLayout = "Subfolder";
          TorrentExportDirectory = "${torrents}/.torrents";
        };

        Core.AutoDeleteAddedTorrentFile = "Never";
        LegalNotice.Accepted = true;
        Meta.MigrationVersion = 8;

        Network = {
          Cookies = "@Invalid()";
          PortForwardingEnabled = false;
          Proxy.OnlyForTorrents = false;
        };

        Preferences = {
          Advanced = {
            RecheckOnCompletion = false;
            trackerPort = 9000;
            trackerPortForwarding = false;
          };
          Connection.ResolvePeerCountries = true;
          Downloads = {
            SavePath = "${torrents}/";
            TempPath = "${torrents}/temp/";
          };
          General.Locale = "en";
          Scheduler.days = "EveryDay";
          WebUI = {
            Address = "*";
            AlternativeUIEnabled = false;
            AuthSubnetWhitelist = "0.0.0.0/0";
            AuthSubnetWhitelistEnabled = true;
            BanDuration = 3600;
            CSRFProtection = true;
            ClickjackingProtection = true;
            HostHeaderValidation = false;
            LocalHostAuth = false;
            MaxAuthenticationFailCount = 5;
            ReverseProxySupportEnabled = true;
            SecureCookie = true;
            ServerDomains = "*";
            SessionTimeout = 3600;
            TrustedReverseProxiesList = "${hostVethIp},127.0.0.1";
            UseUPnP = false;
          };
        };

        RSS.AutoDownloader = {
          DownloadRepacks = false;
          SmartEpisodeFilter = "";
        };
      };
    };
  };
}
