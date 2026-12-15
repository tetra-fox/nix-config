let
  common = import ./_common.nix;
in {
  flake.modules = {
    nixos.sshd = {
      config,
      lib,
      pkgs,
      ...
    }: let
      persist = config.environment.persistence.main;
      # on a persistent host the keys stay on the volume, nothing binds them into /etc
      keyDir =
        if persist.enable
        then "${persist.persistentStoragePath}/etc/ssh"
        else "/etc/ssh";
    in {
      users.users.${config.lab.user}.openssh.authorizedKeys.keys =
        common.keyringKeys lib;

      services.openssh = {
        enable = true;
        startWhenNeeded = true;

        hostKeys = [
          {
            type = "ed25519";
            path = "${keyDir}/ssh_host_ed25519_key";
          }
          {
            type = "rsa";
            bits = 4096;
            path = "${keyDir}/ssh_host_rsa_key";
          }
        ];

        settings = {
          # drop DH moduli under requiredRSASize, the size column is bits minus one.
          # ModuliFile is types.path and won't coerce a derivation
          ModuliFile = "${pkgs.runCommand "ssh-moduli-hardened" {} ''
            awk '$5 >= ${toString (common.requiredRSASize - 1)}' ${pkgs.openssh}/etc/ssh/moduli > $out
          ''}";

          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [config.lab.user];

          KexAlgorithms = common.kexAlgorithms;
          Ciphers = common.ciphers;
          Macs = common.macs;
          HostKeyAlgorithms = common.hostKeyAlgorithms;
          PubkeyAcceptedAlgorithms = common.pubkeyAcceptedAlgorithms;
          CASignatureAlgorithms = common.caSignatureAlgorithms;
          RequiredRSASize = common.requiredRSASize;

          MaxStartups = common.maxStartups;
          PerSourceMaxStartups = common.perSourceMaxStartups;
        };
      };
    };

    # sshd keeps the first value it sees and the stock config Includes sshd_config.d/* first,
    # so a 000- drop-in overrides macos' 100-macos.conf and defaults
    darwin.sshd = {
      config,
      lib,
      ...
    }: let
      # no DH-GEX: macos' stock moduli still has 2048-bit groups
      kex = lib.filter (k: k != "diffie-hellman-group-exchange-sha256") common.kexAlgorithms;
    in {
      environment.etc."ssh/sshd_config.d/000-nix-darwin.conf".text = ''
        PasswordAuthentication no
        KbdInteractiveAuthentication no
        PermitRootLogin no
        AllowUsers ${config.lab.user}

        KexAlgorithms ${lib.concatStringsSep "," kex}
        Ciphers ${lib.concatStringsSep "," common.ciphers}
        Macs ${lib.concatStringsSep "," common.macs}
        HostKeyAlgorithms ${common.hostKeyAlgorithms}
        PubkeyAcceptedAlgorithms ${common.pubkeyAcceptedAlgorithms}
        CASignatureAlgorithms ${common.caSignatureAlgorithms}
        RequiredRSASize ${toString common.requiredRSASize}

        MaxStartups ${common.maxStartups}
        PerSourceMaxStartups ${toString common.perSourceMaxStartups}
      '';

      # not via home-manager: ~/.ssh/authorized_keys would symlink into the group-writable
      # store, and StrictModes refuses it
      users.users.${config.lab.user}.openssh.authorizedKeys.keys =
        common.keyringKeys lib;

      # keep Remote Login on. launchctl instead of systemsetup so activation
      # doesn't need Full Disk Access. bootstrap fails on an already loaded daemon, the usual
      # case after the first activation, so its error is dropped
      system.activationScripts.postActivation.text = ''
        launchctl enable system/com.openssh.sshd
        launchctl bootstrap system /System/Library/LaunchDaemons/ssh.plist 2>/dev/null || true
      '';
    };
  };
}
