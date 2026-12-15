{inputs, ...}: {
  flake.modules.homeManager.discord = {config, ...}: {
    imports = [inputs.nixcord.homeModules.default];

    programs.nixcord = {
      enable = true;
      # nixcord's openasar.patch and nixpkgs' openasar postPatch both rewrite the openh264
      # filename in cmdSwitches.js, so the --replace-fail in nixpkgs finds nothing to match.
      # nixcord's pinned nixpkgs predates that postPatch.
      # TODO: remove once nixcord drops the cmdSwitches.js hunks from its patch
      useGlobalPkgs = false;
      discord = {
        vencord.enable = true;
        krisp.enable = true;
        openASAR.enable = true;
        settings = {
          openH264Enabled = true;
          offloadAdmControls = true;
          BACKGROUND_COLOR = "#000000";
          openasar = {
            setup = true;
            cmdPreset = "balanced";
            noTrack = true;
            noTyping = true;
            themeSync = true;
            quickstart = true;
            multiInstance = false;
          };
        };
      };
      userPlugins.noH265Decode = ./plugins/noH265Decode;
      extraConfig.plugins.NoH265Decode.enable = true;
      config = {
        plugins = {
          clearUrls.enable = true;
          fakeNitro.enable = true;
          expressionManager.enable = true;
          shikiCodeblocks.enable = true;
          typingTweaks.enable = true;
          unindent.enable = true;
          userMessagesPronouns.enable = true;
          revealAllSpoilers.enable = true;
          platformIndicators.enable = true;
          mutualGroupDms.enable = true;
          imageZoom.enable = true;
          fixImagesQuality.enable = true;
        };
      };
    };

    my.autostart.apps.discord = {
      exec = "${config.programs.nixcord.finalPackage.discord}/bin/discord --start-minimized";
      tray = true;
    };
  };
}
