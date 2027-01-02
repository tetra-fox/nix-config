# runs jellyfin's ffmpeg on the site's transcoder. the transcoder's ffmpeg opens files through the
# client, as jellyfin's user, so nothing is shared. nothing here applies while no host provides one
{
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  transcoder = topo.provider "transcoder";
  active = transcoder.hosts != [];
  localFfmpeg = pkgs.jellyfin-ffmpeg;

  # jellyfin looks for ffprobe next to ffmpeg. probing needs no gpu, so it stays here
  ffmpeg = pkgs.runCommand "jellyfin-remote-ffmpeg" {} ''
    mkdir -p $out/bin
    ln -s ${lib.getExe pkgs.ffmpeg-over-ip} $out/bin/ffmpeg
    ln -s ${localFfmpeg}/bin/ffprobe $out/bin/ffprobe
  '';

  # overriding jellyfin-ffmpeg would recompile jellyfin for a path in its launcher
  package = pkgs.runCommand "jellyfin-remote-${pkgs.jellyfin.version}" {inherit (pkgs.jellyfin) meta version;} ''
    mkdir -p $out/bin
    substitute ${lib.getExe pkgs.jellyfin} $out/bin/jellyfin \
      --replace-fail ${localFfmpeg}/bin/ffmpeg ${ffmpeg}/bin/ffmpeg
    chmod +x $out/bin/jellyfin
  '';
in {
  # each option is gated alone and named here: the lookup reads networking.hostName, and the module
  # system needs every option's name before it has that
  services.jellyfin = {
    package = lib.mkIf active package;
    hardwareAcceleration = {
      type = lib.mkIf active transcoder.facts.type;
      device = lib.mkIf active transcoder.facts.device;
    };
    transcoding = {
      enableHardwareEncoding = lib.mkIf active true;
      hardwareDecodingCodecs = lib.mkIf active (lib.genAttrs transcoder.facts.decode (_: true));
      hardwareEncodingCodecs = lib.mkIf active (lib.genAttrs transcoder.facts.encode (_: true));
    };
  };

  sops = {
    secrets."transcoder/auth_secret" = lib.mkIf active {};
    templates."ffmpeg-over-ip-client.json" = lib.mkIf active {
      owner = config.services.jellyfin.user;
      restartUnits = ["jellyfin.service"];
      content = builtins.toJSON {
        address = "${transcoder.ip}:${toString transcoder.facts.port}";
        authSecret = config.sops.placeholder."transcoder/auth_secret";
        log = "${config.services.jellyfin.logDir}/ffmpeg-over-ip.log";
        # remuxes and jellyfin's startup checks still work with the transcoder down. a gpu
        # transcode fails, its arguments name hardware this host doesn't have
        fallbackToLocal = true;
      };
    };
  };

  systemd.services.jellyfin = {
    environment = lib.mkIf active {
      FFMPEG_OVER_IP_CLIENT_CONFIG = config.sops.templates."ffmpeg-over-ip-client.json".path;
    };
    # where the client looks for the fallback
    path = lib.mkIf active [localFfmpeg];
  };
}
