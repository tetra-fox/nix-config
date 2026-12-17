{config, ...}: let
  inherit (config.flake.modules) nixos darwin homeManager generic;

  # the half nixos and darwin share
  common = {
    lib,
    pkgs,
    ...
  }: {
    imports = [
      generic.nixpkgs
      generic.zsh
      generic.nix-purge
      generic.sudo-keepalive
    ];

    # situational kit lives in modules/toolsets, imported per host
    environment.systemPackages = with pkgs;
      [
        _7zz # p7zip is unmaintained
        bind # dig
        btop
        fd
        file
        jq
        lsof
        mtr
        ncdu
        pv
        ripgrep
        tree
        unrar
        unzip
        wget
        yq-go
        zellij
        zip
      ]
      # so ssh sessions from the workstation terminals render. darwin would have
      # to build them from source, and they ship their own terminfo there
      ++ lib.optionals stdenv.hostPlatform.isLinux [
        kitty.terminfo
        ghostty.terminfo
      ];
  };

  # the nixos half, also the base of the wsl variant
  system = {
    config,
    lib,
    pkgs,
    ...
  }: {
    imports = [
      common
      nixos.fstrim
      nixos.nix
      nixos.sshd
      nixos.nh
    ];

    users.users.${config.lab.user} = {
      isNormalUser = true;
      uid = lib.mkDefault 1000;
      extraGroups = ["wheel"];
    };

    time.timeZone = lib.mkDefault "UTC";

    i18n = {
      defaultLocale = lib.mkDefault "en_US.UTF-8";
      extraLocaleSettings = lib.mkDefault {
        LC_TIME = "en_GB.UTF-8";
        LC_MEASUREMENT = "en_GB.UTF-8";
      };
    };

    console.keyMap = lib.mkDefault "us";

    # source-scoped firewall.extraInputRules are silently ignored under the iptables backend
    networking.nftables.enable = lib.mkDefault true;

    services = {
      earlyoom.enable = true;
      dbus.implementation = "broker";
      # imports the old perl script's uid-map on first run, so allocated ids don't move
      userborn.enable = true;

      resolved = {
        enable = true;
        settings.Resolve = {
          # unset, resolved falls back to its built-in public resolvers and skips split-horizon
          # and the rpz blocklists
          FallbackDNS = [];
          # avahi answers mdns where it's wanted
          LLMNR = false;
          MulticastDNS = false;
        };
      };
    };

    # the nixpkgs default minus perl
    environment.defaultPackages = [pkgs.rsync pkgs.strace];
    # perl, and disko + proxmox-vm stand in for the hardware config it writes
    system.tools.nixos-generate-config.enable = false;

    zramSwap.enable = lib.mkDefault true;

    # also replaces su with sudo-rs's
    security.sudo-rs.enable = true;

    # earlyoom is the only oom killer
    systemd.oomd.enable = lib.mkForce false;

    boot = {
      tmp.cleanOnBoot = true;

      # protocols any user can autoload by opening a socket, each with a history of
      # privilege-escalation bugs and nothing here that speaks them. explicit modprobe still works
      blacklistedKernelModules = [
        "sctp"
        "rds"
        "tipc"
        "atm"
        "x25"
        "can"
        "n_hdlc"
        "kcm"
        "rxrpc"
        "phonet"
        "ieee802154"
      ];

      # same reasoning for tty line disciplines, unprivileged ioctls could autoload one
      kernel.sysctl."dev.tty.ldisc_autoload" = 0;
    };
  };
in {
  flake.modules = {
    nixos.base = system;

    # the nixos baseline under wsl. windows owns the loader and dns, so no boot profile and no resolved
    nixos.base-wsl = {lib, ...}: {
      imports = [
        system
        nixos.wsl
      ];

      # wsl writes /etc/resolv.conf itself
      services.resolved.enable = lib.mkForce false;

      # windows sizes the vm's swap
      zramSwap.enable = false;
    };

    darwin.base = {
      config,
      lib,
      ...
    }: {
      imports = [
        common
        darwin.nix
        darwin.sshd
      ];

      # nix-darwin ignores `shell` for users not in knownUsers. 501 is the first macos user
      users.knownUsers = [config.lab.user];
      users.users.${config.lab.user} = {
        uid = lib.mkDefault 501;
        home = "/Users/${config.lab.user}";
      };

      # user-scoped system.defaults and homebrew run as this user
      system.primaryUser = config.lab.user;

      # sudo via touch id. pam_reattach keeps it working inside zellij
      security.pam.services.sudo_local = {
        touchIdAuth = true;
        reattach = true;
      };

      # keep the nix store out of time machine. best effort: activation runs under set -e, and a
      # failed exclusion should not fail a switch
      system.activationScripts.postActivation.text = ''
        tmutil addexclusion -p /nix 2>/dev/null || true
      '';

      # no time.timeZone, macos sets it by location
    };

    homeManager.base = {
      config,
      lib,
      options,
      ...
    }: {
      imports = [
        homeManager.zsh
        homeManager.starship
      ];

      config = lib.mkMerge [
        {home.stateVersion = lib.mkDefault "26.05";}
        # hm only declares systemd options on linux. a pkgs.stdenv guard would infinitely
        # recurse, config's shape can't depend on pkgs
        (lib.optionalAttrs (options ? systemd) {
          systemd.user.sessionVariables = config.home.sessionVariables;
        })
      ];
    };
  };
}
