{
  fleet.caps = {
    auth-server.description = "the site's authentik server";
    auth-ldap.description = "the site's authentik ldap outpost";
    auth-client.description = "a host whose services sign in through the site's authentik, publishing what authentik registers for them";
  };

  flake.modules.nixos.authentik = {
    config,
    lib,
    pkgs,
    topo,
    ...
  }: let
    siteData = config.lab.site.dataDir;
    cfg = config.lab.authentik;

    # full patch tag: no podman-auto-update here, so a floating tag never re-pulls. bump one
    # major at a time, latest patch first
    authentikTag = "2026.8.5";
    authentikDataVol = "${siteData}/authentik/data:/data";
    authentikTemplatesVol = "${siteData}/authentik/custom-templates:/templates";

    dbHost = topo.dbEndpointIp;
    # database and role share the name
    db = "authentik";
    dbPasswordSecret = "postgres/roles/${db}/password";
    authHost = "auth.${config.lab.site.domain}";

    clientOptions = (import ./_clients.nix {inherit lib;}).options;
    clientHosts = (topo.provider "auth-client").each;
    # typed here, so a bad fact fails naming the host that published it
    published =
      (lib.evalModules {
        modules =
          [{options = clientOptions;}]
          ++ map (p: {
            _file = "${p.host}'s auth-client facts";
            config = p.facts;
          })
          clientHosts;
      }).config;
    clients = lib.genAttrs ["oidc" "ldap"] (kind: cfg.clients.${kind} // published.${kind});
    # every oidc, ldap and forward_auth slug renders an application with that slug, so a slug
    # registered twice would merge two clients into one app or silently shadow one
    slugs =
      lib.concatMap (kind: lib.attrNames cfg.clients.${kind} ++ lib.concatMap (p: lib.attrNames (p.facts.${kind} or {})) clientHosts) ["oidc" "ldap"]
      ++ blueprints.forwardAuthSlugs;
    duplicates = lib.filter (slug: lib.count (s: s == slug) slugs > 1) (lib.unique slugs);

    blueprints = import ./_generated-blueprints.nix {inherit config lib pkgs topo clients;};

    media = (topo.provider "media").facts;

    authentikBase = {
      image = "ghcr.io/goauthentik/server:${authentikTag}";
      labels = config.lab.podman.autoUpdate.containerLabels;
      environment = {
        AUTHENTIK_POSTGRESQL__HOST = "postgres-host";
        AUTHENTIK_POSTGRESQL__NAME = db;
        AUTHENTIK_POSTGRESQL__USER = db;
        # without the edge hosts every login and lockout is attributed to the proxy address.
        # 10.88.0.0/16 is podman's bridge
        AUTHENTIK_LISTEN__TRUSTED_PROXY_CIDRS =
          lib.concatStringsSep ","
          (["127.0.0.1/32" "::1/128" "10.88.0.0/16"] ++ map (ip: "${ip}/32") (topo.provider "edge").ips);
        AUTHENTIK_WEB__WORKERS = "4";
        # scheme and host only, no path
        AUTHENTIK_WEB__BASE_URL = "https://${authHost}";
        # seconds a failed-login score lasts before the reputation policies forget it.
        # each failure restarts it
        AUTHENTIK_REPUTATION__EXPIRY = "3600";
      };
      environmentFiles = [config.sops.templates."authentik.env".path];
      extraOptions = [
        "--shm-size=512m"
        "--add-host=postgres-host:${dbHost}"
      ];
    };
  in {
    options.lab.authentik = {
      enable = lib.mkEnableOption "run the authentik SSO containers (server/worker/ldap) on this host";

      # baked into the image and published 1:1
      # TODO: drop with the topology wrappers, a let binding does once nothing outside reads it
      port = lib.mkOption {
        type = lib.types.port;
        readOnly = true;
        default = 9000;
      };

      forwardAuthGroup = lib.mkOption {
        type = lib.types.str;
        default = "arr_users";
        description = "group bound to every forward_auth route's app; must already exist in authentik";
      };

      # TODO: drop with the topology wrappers, a let binding does once nothing outside reads it
      ldapBaseDn = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = lib.concatMapStringsSep "," (part: "DC=${part}") (lib.splitString "." config.lab.site.domain);
        description = "base DN of the LDAP outpost, built from the site domain";
      };

      ldapBindUser = lib.mkOption {
        type = lib.types.str;
        default = "ldapservice";
        description = "service account LDAP clients bind and search as; its app password is the bind password";
      };

      ldapPort = lib.mkOption {
        type = lib.types.port;
        default = 3389;
        description = "host port the LDAP outpost is published on (internal VLAN); the container side stays 3389";
      };

      clients = lib.mkOption {
        type = lib.types.submodule {options = clientOptions;};
        default = {};
        description = "clients registered from this host, for those with no nix module to publish them under auth-client (appliances). see _clients.nix";
      };
    };

    config = lib.mkIf cfg.enable {
      lab = {
        topology = {
          provides = ["auth-server" "auth-ldap"];
          publish = {
            auth-server = {inherit (cfg) port;};
            auth-ldap = {
              port = cfg.ldapPort;
              baseDn = cfg.ldapBaseDn;
              bindUser = cfg.ldapBindUser;
            };
            # the db host creates it from here
            db-client.roles.${db} = {
              passwordSecret = dbPasswordSecret;
              owns = [db];
            };
          };
          routes = [
            {
              host = authHost;
              inherit (cfg) port;
              # podman's published port DNATs before the input chain
              openFirewall = false;
            }
          ];
        };
        postgres.client.enable = true;
      };

      # the unit names and the trusted bridge below are podman's
      virtualisation.oci-containers.backend = "podman";

      lab.authentik.clients = import ./_legacy-clients.nix {
        inherit (config.lab.site) domain;
        proxmoxNodes = lib.attrNames config.lab.appliances.proxmoxNodes;
        mediaHost =
          if media == null
          then null
          else media.host;
      };

      assertions = [
        {
          assertion = duplicates == [];
          message = "authentik clients registered more than once, across lab.authentik.clients, site hosts' auth-client facts and forward_auth routes: ${toString duplicates}";
        }
      ];

      sops.secrets =
        {
          ${dbPasswordSecret} = {};
          "authentik/secret_key" = {};
          "authentik/ldap_outpost/token" = {};
          "jellyfin/ldap/bind_password" = {};
          # a whole blueprint, so usernames and emails stay out of the repo. the worker runs as 1000
          "authentik/users_blueprint" = {
            uid = 1000;
            restartUnits = ["podman-auth-worker.service"];
          };
        }
        // lib.genAttrs (lib.mapAttrsToList (_: c: c.clientSecret) clients.oidc) (_: {});

      sops.templates = {
        "authentik.env".restartUnits = ["podman-auth-server.service" "podman-auth-worker.service"];
        "authentik.env".content = ''
          AUTHENTIK_POSTGRESQL__PASSWORD=${config.sops.placeholder.${dbPasswordSecret}}
          AUTHENTIK_SECRET_KEY=${config.sops.placeholder."authentik/secret_key"}
        '';
        # the worker runs as 1000. discovery on its startup sees the new hash and applies it
        "authentik-oidc-providers.yaml" = {
          uid = 1000;
          restartUnits = ["podman-auth-worker.service"];
          content = blueprints.oidcProvidersBlueprint;
        };
        "authentik-ldap-secrets.yaml" = {
          uid = 1000;
          restartUnits = ["podman-auth-worker.service"];
          content = blueprints.ldapSecretsBlueprint;
        };
        "authentik-ldap.env".restartUnits = ["podman-auth-ldap.service"];
        "authentik-ldap.env".content = "AUTHENTIK_TOKEN=${config.sops.placeholder."authentik/ldap_outpost/token"}\n";
      };

      virtualisation.oci-containers.containers = {
        auth-server =
          authentikBase
          // {
            cmd = ["server"];
            # internal VLAN only, the edge proxies from there
            ports = [
              "${config.lab.site.internalIp}:${toString cfg.port}:${toString cfg.port}"
              "${config.lab.site.internalIp}:9444:9443"
            ];
            volumes = [
              authentikDataVol
              authentikTemplatesVol
              "${./assets}:/data/media/public/${blueprints.assetsDir}:ro"
            ];
          };

        auth-worker =
          authentikBase
          // {
            cmd = ["worker"];
            # the image ships its own blueprints under /blueprints
            volumes = [
              authentikDataVol
              "${siteData}/authentik/certs:/certs"
              authentikTemplatesVol
              "${blueprints.blueprintsDir}:/blueprints/custom:ro"
              "${config.sops.secrets."authentik/users_blueprint".path}:/blueprints/private/users.yaml:ro"
              "${config.sops.templates."authentik-oidc-providers.yaml".path}:/blueprints/private/oidc-providers.yaml:ro"
              "${config.sops.templates."authentik-ldap-secrets.yaml".path}:/blueprints/private/ldap-secrets.yaml:ro"
            ];
          };

        auth-ldap = {
          image = "ghcr.io/goauthentik/ldap:${authentikTag}";
          labels = config.lab.podman.autoUpdate.containerLabels;
          dependsOn = ["auth-server"];
          environment = {
            AUTHENTIK_HOST = "http://auth-server:${toString cfg.port}";
            AUTHENTIK_INSECURE = "true";
          };
          ports = ["${config.lab.site.internalIp}:${toString cfg.ldapPort}:3389"];
          environmentFiles = [config.sops.templates."authentik-ldap.env".path];
          # host-gateway has no dnat rule for the internal-vlan-only server port
          extraOptions = ["--add-host=auth-server:${config.lab.site.internalIp}"];
        };
      };

      # plaintext ldap, same internal-VLAN trust model as postgres
      networking.firewall.interfaces.${config.lab.site.internalInterface}.allowedTCPPorts = [cfg.ldapPort];
    };
  };
}
