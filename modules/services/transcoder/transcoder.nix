# a gpu host that runs ffmpeg for the site's jellyfin. jellyfin's half is
# modules/services/jellyfin/_transcoder.nix
{fleet, ...}: {
  fleet.caps.transcoder.description = "a gpu host that runs ffmpeg for the site's jellyfin";

  fleet.isolation.transcoder.lab.transcoder = {
    enable = true;
    type = "nvenc";
    device = "/dev/nvidia0";
  };

  flake.modules.nixos.transcoder = {
    config,
    lib,
    pkgs,
    topo,
    ...
  }: let
    cfg = config.lab.transcoder;
    port = 5050;
  in {
    options.lab.transcoder = {
      enable = lib.mkEnableOption "transcoding for the site's jellyfin on this host";

      type = lib.mkOption {
        type = lib.types.str;
        description = "services.jellyfin.hardwareAcceleration.type for this host's gpu";
        example = "nvenc";
      };

      device = lib.mkOption {
        type = lib.types.str;
        description = "the gpu's device node on this host";
        example = "/dev/nvidia0";
      };

      decode = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "codecs the gpu decodes, names from services.jellyfin.transcoding.hardwareDecodingCodecs";
        example = ["h264" "hevc" "hevc10bit"];
      };

      encode = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "codecs the gpu encodes besides h264, names from services.jellyfin.transcoding.hardwareEncodingCodecs";
        example = ["hevc"];
      };
    };

    config = lib.mkIf cfg.enable {
      lab.topology = {
        provides = ["transcoder"];
        publish.transcoder = {
          inherit (cfg) type device decode encode;
          inherit port;
        };
      };

      sops = {
        secrets."transcoder/auth_secret" = {};
        templates."ffmpeg-over-ip-server.json" = {
          restartUnits = ["ffmpeg-over-ip.service"];
          content = builtins.toJSON {
            address = "${config.lab.site.internalIp}:${toString port}";
            authSecret = config.sops.placeholder."transcoder/auth_secret";
            log = "stdout";
          };
        };
      };

      systemd.services.ffmpeg-over-ip = {
        description = "ffmpeg for jellyfin on this host's gpu";
        wantedBy = ["multi-user.target"];
        wants = ["network-online.target"];
        after = ["network-online.target"];
        environment = {
          # burned-in subtitles without a font of their own use this host's
          FONTCONFIG_FILE = pkgs.makeFontsConf {fontDirectories = [pkgs.noto-fonts pkgs.noto-fonts-cjk-sans];};
          # both default to $HOME, which DynamicUser doesn't have. cuda compiles its filters on first
          # use, and without a cache every hdr transcode starts 7s late
          CUDA_CACHE_PATH = "/var/cache/ffmpeg-over-ip/cuda";
          XDG_CACHE_HOME = "/var/cache/ffmpeg-over-ip";
        };
        serviceConfig = {
          ExecStart = "${lib.getExe' pkgs.ffmpeg-over-ip "ffmpeg-over-ip-server"} --config \${CREDENTIALS_DIRECTORY}/config";
          LoadCredential = "config:${config.sops.templates."ffmpeg-over-ip-server.json".path}";
          DynamicUser = true;
          CacheDirectory = "ffmpeg-over-ip";
          SupplementaryGroups = ["video" "render"];
          Restart = "on-failure";
          RestartSec = 5;

          # ffmpeg parses whatever is in the library. its files come through the client, it needs
          # the gpu and nothing else here
          ProtectHome = true;
          ProtectProc = "invisible";
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
          RestrictNamespaces = true;
          LockPersonality = true;
          CapabilityBoundingSet = "";
        };
      };

      networking.firewall.extraInputRules = fleet.allow-from (topo.provider "media").ips [port];
    };
  };
}
