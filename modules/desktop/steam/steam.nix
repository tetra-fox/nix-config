{inputs, ...}: {
  flake.modules.nixos.steam = {
    config,
    lib,
    pkgs,
    ...
  }: {
    options.lab.steam.lighthouses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = ''
        steamvr basestation ids (LHB-...) to power on when monado starts and put in standby when it stops

        the ids are device facts, set per host. an empty list leaves the power-management unit out.
      '';
    };

    config = {
      # the overlay alone. the input's module also adds nix-community's cache, and each host
      # picks the caches it trusts
      nixpkgs.overlays = [inputs.nixpkgs-xr.overlays.default];

      programs.steam = {
        enable = true;
        package = pkgs.steam.override {
          extraProfile = ''
            # fixes vrchat timezones
            unset TZ
            export PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1
            # proton only sees the compositor's hdr output through wine's wayland driver, xwayland is sdr-only.
            # opt a game out with PROTON_ENABLE_WAYLAND=0 %command%
            export PROTON_ENABLE_WAYLAND=1
          '';
        };
        # recommended proton for vrchat
        # https://wiki.vronlinux.org/docs/vrchat/#recommended-proton
        extraCompatPackages = with pkgs; [
          proton-ge-bin
          proton-rtsp-bin
        ];
      };

      # nix-ld only links the 64-bit loader. proton's 32-bit wine needs /lib/ld-linux.so.2
      # or running it directly fails with "cannot execute: required file not found"
      environment.ldso32 = "${pkgs.pkgsi686Linux.glibc}/lib/ld-linux.so.2";

      # required by some proton games
      boot.kernel.sysctl."vm.max_map_count" = 2147483642;

      programs.gamemode.enable = true;

      services.monado = {
        enable = true;
        defaultRuntime = true;
        highPriority = true;
      };

      systemd.user.services.monado.environment = {
        STEAMVR_LH_ENABLE = "1";
        XRT_COMPOSITOR_COMPUTE = "1";
        IPC_EXIT_WHEN_IDLE = "1";
        IPC_EXIT_WHEN_IDLE_DELAY_MS = "30000";

        # at the default 3000ms, trackers that pair late are dropped for the session
        LH_DISCOVER_WAIT_MS = "8000";

        # fixes vkAcquireXlibDisplayEXT: VK_ERROR_UNKNOWN (0x000058b7a0764a80)
        # https://wiki.vronlinux.org/docs/fossvr/monado/#nvidia-specific-vkacquirexlibdisplayext-vk_error_unknown-0x000058b7a0764a80
        XRT_COMPOSITOR_FORCE_WAYLAND_DIRECT = "1";

        # reduce latency when looking around
        # https://wiki.vronlinux.org/docs/fossvr/monado/#nvidia-specific-latency-when-moving-your-head
        XRT_COMPOSITOR_USE_PRESENT_WAIT = "1";
        U_PACING_COMP_TIME_FRACTION_PERCENT = "90";
      };

      environment.systemPackages = with pkgs; [
        wayvr
      ];

      systemd.user.services.lighthouse-power-management = let
        basestations = lib.concatMapStrings (b: " -b ${b}") config.lab.steam.lighthouses;
      in
        lib.mkIf (config.lab.steam.lighthouses != []) {
          description = "lighthouse power management";

          bindsTo = ["monado.service"];
          before = ["monado.service"];

          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;

            ExecStart = "${pkgs.lighthouse-steamvr}/bin/lighthouse -s on${basestations}";
            ExecStop = "${pkgs.lighthouse-steamvr}/bin/lighthouse -s standby${basestations}";
          };

          wantedBy = ["monado.service"];
        };
    };
  };

  flake.modules.homeManager.steam = {
    config,
    osConfig,
    pkgs,
    ...
  }: {
    # only the system module's package carries the compat tools wrapping
    my.autostart.apps.steam = {
      exec = "${osConfig.programs.steam.package}/bin/steam -silent";
      tray = true;
    };

    # xrizer reads $XRIZER_CUSTOM_BINDINGS_DIR/<controller_type>.json, set per game in steam's launch
    # options: XRIZER_CUSTOM_BINDINGS_DIR=$HOME/.local/share/xrizer-bindings/vrchat %command%
    home.file.".local/share/xrizer-bindings".source = ./_xrizer-bindings;

    # vrchat dumps screenshots inside the wine prefix, so link them out to ~/Pictures/VRChat
    systemd.user.tmpfiles.rules = let
      target = "${config.home.homeDirectory}/Pictures/VRChat";
      link = "${config.home.homeDirectory}/.local/share/Steam/steamapps/compatdata/438100/pfx/drive_c/users/steamuser/Pictures/VRChat";
    in [
      "d ${target} 0755 - - - -"
      "L+ ${link} - - - - ${target}"
    ];

    xdg.configFile = {
      "wayvr/openxr_actions.json5".source = ./_wayvr/openxr_actions.json5;

      # steamvr claims the per-user runtime file, which outranks the system one monado sets
      "openxr/1/active_runtime.json".source = "${osConfig.services.monado.package}/share/openxr/1/openxr_monado.json";

      "openvr/openvrpaths.vrpath".text = let
        steam = "${config.xdg.dataHome}/Steam";
      in
        builtins.toJSON {
          version = 1;
          jsonid = "vrpathreg";

          external_drivers = null;
          config = ["${steam}/config"];

          log = ["${steam}/logs"];

          runtime = [
            "${pkgs.xrizer}/lib/xrizer"
          ];
        };
    };
  };
}
