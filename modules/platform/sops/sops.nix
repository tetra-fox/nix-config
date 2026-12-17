{fleet, ...}: {
  flake.modules.nixos.sops = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.lab.sops;
    sharedDir = ../../../secrets/shared;
    site = fleet.site-prefix config.networking.hostName;
    persistence = config.environment.persistence.main;
    # on the persistent volume directly, like the ssh host keys, so it's there as soon as the
    # volume mounts
    keyDir =
      if persistence.enable
      then "${persistence.persistentStoragePath}/var/lib/sops-nix"
      else "/var/lib/sops-nix";
    keyFile = "${keyDir}/key.txt";
  in {
    # a credential more than one host uses lives once, encrypted to exactly those hosts, e.g.
    # postgres/roles/arr/password in secrets/shared/mesa/postgres-roles-arr-password.yaml. one
    # used across sites, or by a host outside one, sits directly in secrets/shared. every host
    # declaring the secret reads it from there
    options.sops.secrets = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: let
        file = "${lib.replaceStrings ["/"] ["-"] name}.yaml";
        shared = lib.findFirst builtins.pathExists null [
          (sharedDir + "/${site}/${file}")
          (sharedDir + "/${file}")
        ];
      in {
        config.sopsFile = lib.mkIf (shared != null) shared;
      }));
    };

    options.lab.sops.secretsFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = let
        f = ../../../secrets + "/${config.networking.hostName}.yaml";
      in
        if builtins.pathExists f
        then f
        else null;
      defaultText = lib.literalMD "`secrets/<hostName>.yaml` when it exists, else null";
      description = "the encrypted yaml this host's secrets are read from by default";
    };

    config = {
      systemd.services = lib.mkMerge [
        # sops-install-secrets queues its reloads and restarts before it points /run/secrets at the
        # new secrets, so a unit that runs at once reads the old ones. ordering the units after it
        # holds their jobs until it exits
        # TODO: drop once sops-nix queues them after atomicSymlink (pkgs/sops-install-secrets/main.go)
        (lib.mkIf config.sops.useSystemdActivation (lib.genAttrs (map (lib.removeSuffix ".service") (lib.filter (lib.hasSuffix ".service") (lib.unique (lib.concatMap (secret: secret.reloadUnits ++ secret.restartUnits) (lib.attrValues config.sops.secrets))))) (_: {
          after = ["sops-install-secrets.service"];
        })))

        # a hybrid ML-KEM-768 + X25519 key, made on first boot or switch. sops-nix's age.generateKey
        # writes the key only, and .sops.yaml needs the world-readable recipient next to it
        {
          sops-pq-key = {
            # requiredBy so a switch that restarts sops-install-secrets alone pulls this in first.
            # sysinit too, so a host with no secrets yet still gets a recipient
            wantedBy = ["sysinit.target"];
            requiredBy = ["sops-install-secrets.service"];
            after = ["local-fs.target"];
            # sops-install-secrets runs before sysinit.target without default dependencies, so
            # this has to as well to come first
            before = ["sops-install-secrets.service" "sysinit.target" "shutdown.target"];
            conflicts = ["shutdown.target"];
            unitConfig = {
              DefaultDependencies = false;
              RequiresMountsFor = keyDir;
            };
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            script = ''
              if [ ! -e ${keyFile} ]; then
                install -d -m 755 ${keyDir}
                ${pkgs.age}/bin/age-keygen -pq -o ${keyFile}
              fi
              ${pkgs.age}/bin/age-keygen -y ${keyFile} > ${keyDir}/recipient.txt
              chmod 644 ${keyDir}/recipient.txt
            '';
          };
        }
      ];

      sops = {
        # sops-nix derives X25519 and gpg keys from the ssh host keys by default. no file is
        # encrypted to those, and a fallback would hide a missing pq key
        age = {
          inherit keyFile;
          sshKeyPaths = [];
          generateKey = false;
        };
        gnupg.sshKeyPaths = [];

        defaultSopsFile = cfg.secretsFile;
      };
    };
  };
}
