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
    oauth = cfg.oauth.clientId != null;
    # pinned, the store box owns immich's dataset dirs with it and NFS squashes on uid
    uid = 990;
    # the authentik app slug, which also names the issuer path
    oidcSlug = "immich";
    oidcSecret = "immich/oidc/client_secret";
  in {
    imports = [(lib.modules.importApply ./_settings.nix {inherit fqdn oidcSlug oidcSecret;})];

    options.lab.immich = {
      mediaLocation = lib.mkOption {
        type = lib.types.path;
        default = "/mnt/immich";
        description = ''
          library and db-dump location, an NFS mount of megamax/immich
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
          assertion = !oauth || (topo.provider "auth-server").url != null;
          message = "lab.immich.oauth.clientId is set but immich's oauth issuerUrl derives from the same-site auth-server route and no host in this site provides 'auth-server'; deploy authentik there or unset the clientId.";
        }
      ];

      lab.topology = lib.mkMerge [
        {
          provides = ["immich"];
          # the store box owns immich's dataset dirs with this uid, the export doesn't squash
          publish.immich = {inherit uid;};
          # uploads are one request per asset, this is the only body cap in the path
          routes = [
            {
              host = fqdn;
              port = config.services.immich.port;
              maxBodySize = "128GB";
            }
          ];
        }

        (lib.mkIf oauth {
          provides = ["auth-client"];
          # immich keys accounts on email and takes its role from entitlements. it only applies
          # a role of admin or user, anything else leaves the account as is
          publish.auth-client.oidc.${oidcSlug} = {
            title = "Immich";
            inherit (cfg.oauth) clientId;
            clientSecret = oidcSecret;
            redirectUris = [
              "https://${fqdn}/auth/login"
              "https://${fqdn}/user-settings"
              "app.immich:///oauth-callback"
            ];
            scopes = ["email" "entitlements"];
            appGroup = "Media";
            accessGroups = ["immich_users"];
            entitlements = {
              admin = ["sysadmin"];
              user = ["immich_users"];
            };
          };
        })
      ];

      sops.secrets.${oidcSecret} = lib.mkIf oauth {
        owner = config.services.immich.user;
        group = config.services.immich.group;
        restartUnits = ["immich-server.service"];
      };

      users.users.immich.uid = uid;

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
