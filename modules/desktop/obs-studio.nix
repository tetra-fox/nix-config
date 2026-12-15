{
  flake.modules.nixos.obs-studio = {config, ...}: {
    boot = {
      extraModulePackages = with config.boot.kernelPackages; [
        v4l2loopback
      ];

      kernelModules = ["v4l2loopback"];

      extraModprobeConfig = ''
        options v4l2loopback devices=1 video_nr=1 card_label="OBS Cam" exclusive_caps=1
      '';
    };

    security.polkit.enable = true;
  };

  flake.modules.homeManager.obs-studio = {pkgs, ...}: let
    obs = pkgs.obs-studio.override {
      cudaSupport = true;
    };
  in {
    programs.obs-studio = {
      enable = true;

      package = obs;

      plugins = with pkgs.obs-studio-plugins; [
        obs-pipewire-audio-capture
        obs-vkcapture
        pkgs.obs-kwin-capture
        wlrobs
      ];
    };

    # obs-kwin-capture looks for this entry in XDG_DATA_DIRS before writing its
    # own into ~/.local/share/applications. Exec has to be the binary obs runs as
    home.packages = [
      (pkgs.writeTextDir "share/applications/org.codeberg.marvin1099.obskwin.kwin.desktop" ''
        [Desktop Entry]
        Type=Application
        Name=OBS KWin screencast permission
        Exec=${obs}/bin/.obs-wrapped
        X-KDE-Wayland-Interfaces=zkde_screencast_unstable_v1
        NoDisplay=true
      '')
    ];
  };
}
