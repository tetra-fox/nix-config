{
  config,
  lib,
  modules,
  pkgs,
  ...
}: {
  imports = [
    ./common.nix
    modules.platform.fstrim.system
    modules.platform.nix.system
    # off until a site turns environment.persistence.main on
    modules.platform.impermanence.system
    modules.services.sshd.system
    modules.cli.nh.system
    modules.platform.systemd-boot.system
    modules.platform.lanzaboote.system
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
}
