# library is NFS from megamax/immich, postgres is local (PGDATA on nfs corrupts).
# immich's own db dump lands in <mediaLocation>/backups, so one restic snapshot of
# megamax/immich holds a consistent library and db
_: {
  fleet.caps.immich.description = "the site's immich";

  flake.modules.nixos.immich = {
    config,
    lib,
    topo,
    ...
  }: let
    cfg = config.lab.immich;
    fqdn = "immich.${config.lab.site.domain}";
  in {
    imports = [(lib.modules.importApply ./_settings.nix {inherit fqdn;})];

    options.lab.immich = {
      mediaLocation = lib.mkOption {
        type = lib.types.path;
        default = "/mnt/immich";
        description = ''
          library and db-dump location, an NFS mount of megamax/immich
        '';
      };

      # TODO: drop with the topology wrappers
      uid = lib.mkOption {
        type = lib.types.int;
        default = 990;
        description = ''
          pinned uid, must match the store box's owner of /mnt/megamax/immich since NFS
          squashes on uid
        '';
      };

      oauth.clientId = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          authentik's client id for immich. null disables oauth, password login stays on
        '';
      };
    };

    config = {
      assertions = [
        {
          assertion = topo.myIp != null;
          message = "immich listens on this host's east-west address (lab.site.internalIp, falling back to hostIp); neither is set.";
        }
        {
          assertion = cfg.oauth.clientId == null || (topo.provider "auth-server").url != null;
          message = "lab.immich.oauth.clientId is set but immich's oauth issuerUrl derives from the same-site auth-server route and no host in this site provides 'auth-server'; deploy authentik there or unset the clientId.";
        }
      ];

      lab.topology = {
        provides = ["immich"];
        # the store box owns immich's dataset dirs with this uid, the export doesn't squash
        publish.immich = {inherit (cfg) uid;};
        # uploads are one request per asset, this is the only body cap in the path
        routes = [
          {
            host = fqdn;
            port = config.services.immich.port;
            maxBodySize = "128GB";
          }
        ];
      };

      sops.secrets."immich/oidc/client_secret" = lib.mkIf (cfg.oauth.clientId != null) {
        owner = config.services.immich.user;
        group = config.services.immich.group;
        restartUnits = ["immich-server.service"];
      };

      users.users.immich.uid = cfg.uid;

      environment.persistence.main.directories = [
        "/var/lib/immich"
        "/var/lib/postgresql"
        "/var/lib/redis-immich"
        # the machine-learning models, several gb
        "/var/cache/immich"
      ];

      # nixpkgs adds a tmpfiles rule that chmods mediaLocation to 0700. root is squashed on the nfs
      # export, so it fails on every tmpfiles run, and the store box already creates the dir 0700
      systemd.tmpfiles.settings.immich = lib.mkForce {};

      services.immich = {
        enable = true;
        inherit (cfg) mediaLocation;
        # same address caddy resolves for this host
        host = topo.myIp;
        openFirewall = false;
        machine-learning.enable = true;
        # never unload, the ~4gb clip model takes seconds to reload on the first search
        machine-learning.environment.MACHINE_LEARNING_MODEL_TTL = "0";
      };
    };
  };
}
