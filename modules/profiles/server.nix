{config, ...}: let
  inherit (config.flake.modules) nixos homeManager;
in {
  # logging ships to the site's monitoring server, which a real site always has
  fleet.isolation.server = {lab.topology.provides = ["monitoring"];};

  flake.modules = {
    nixos.server = {
      config,
      lib,
      ...
    }: {
      imports = [
        nixos.base
        nixos.boot

        nixos.proxmox-vm
        nixos.disko-proxmox-vm
        nixos.impermanence

        # exporters on every server. lab.monitoring.server.enable makes the site's mon box the one
        # that scrapes them
        nixos.monitoring
        nixos.logging

        # defaults to secrets/<hostname>.yaml, null on hosts without one
        nixos.sops
      ];

      lab.logging.enable = true;

      home-manager.users.${config.lab.user}.imports = [homeManager.server];

      # every server disk shares one thin pool with little headroom, so gc and fstrim nightly
      # to hand freed blocks back the same day. see SCHEDULE.md
      programs.nh.clean = {
        dates = "*-*-* 12:00:00";
        extraArgs = "--keep-since 2d";
      };

      # a vm makes its own secure boot keys on first boot and systemd-boot enrolls them on the
      # next, which needs the pve efi disk created without pre-enrolled keys
      boot.lanzaboote = {
        autoGenerateKeys.enable = true;
        autoEnrollKeys.enable = true;
      };

      environment.variables.BROWSER = "echo";

      # safe only because servers are ssh-key only with no physical access
      security.sudo-rs.wheelNeedsPassword = lib.mkDefault false;

      networking = {
        useDHCP = lib.mkDefault true;
        firewall.allowPing = lib.mkDefault true;
      };

      services = {
        qemuGuest.enable = lib.mkDefault true;
        udisks2.enable = lib.mkDefault false;
        # journals ship to loki, the local copy only has to cover an outage
        journald.settings.Journal = {
          SystemMaxUse = lib.mkDefault "200M";
          RuntimeMaxUse = lib.mkDefault "64M";
          MaxRetentionSec = lib.mkDefault "2week";
        };
        fstrim.interval = "*-*-* 12:30:00";
      };

      i18n.supportedLocales = lib.mkDefault [
        "en_US.UTF-8/UTF-8"
        "en_GB.UTF-8/UTF-8"
        "C.UTF-8/UTF-8"
      ];

      documentation = {
        nixos.enable = lib.mkDefault false;
        doc.enable = lib.mkDefault false;
        info.enable = lib.mkDefault false;
        man.cache.enable = lib.mkDefault false;
      };

      # blocks kexec. its nohibernate param costs nothing since servers never sleep
      security.protectKernelImage = true;

      boot.kernel.sysctl = {
        # a large share of recent kernel privilege-escalation bugs. the only users on the fleet
        # are libuv's epoll batching, which falls back to plain epoll when setup is refused
        "kernel.io_uring_disabled" = 2;
        # hides kernel addresses from root too. kept off hara, where perf needs them
        "kernel.kptr_restrict" = 2;
        "vm.swappiness" = lib.mkDefault 10;
        "vm.vfs_cache_pressure" = lib.mkDefault 50;
        "net.ipv4.tcp_congestion_control" = lib.mkDefault "bbr";
        "net.core.default_qdisc" = lib.mkDefault "fq";
        "net.ipv4.tcp_fastopen" = lib.mkDefault 3;
      };

      fonts = {
        packages = lib.mkDefault [];
        fontDir.enable = lib.mkDefault false;
        fontconfig.enable = lib.mkDefault false;
      };

      xdg = {
        sounds.enable = lib.mkDefault false;
        mime.enable = lib.mkDefault false;
        menus.enable = lib.mkDefault false;
        icons.enable = lib.mkDefault false;
        autostart.enable = lib.mkDefault false;
      };

      # headless: the settings gui pulls gtk, va-api pulls gstreamer and pipewire, cuda and nvenc need neither
      hardware.nvidia = {
        powerManagement.enable = false;
        nvidiaSettings = false;
        videoAcceleration = false;
      };

      systemd = {
        # emergency mode waits on a console nobody watches, let the watchdog reboot instead
        enableEmergencyMode = false;

        settings.Manager = {
          RuntimeWatchdogSec = lib.mkDefault "20s";
          RebootWatchdogSec = lib.mkDefault "30s";
        };

        sleep.settings.Sleep = {
          AllowSuspend = false;
          AllowHibernation = false;
        };

        # one stuck container can fill /var/lib/systemd/coredump fast
        coredump.settings.Coredump.Storage = lib.mkDefault "none";
      };
    };

    homeManager.server = {
      imports = [homeManager.base];
    };
  };
}
