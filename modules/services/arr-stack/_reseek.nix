{
  inputs,
  netns,
}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  cfg = config.lab.arrStack;
  host = "reseek.${config.lab.site.domain}";
  webPort = config.services.reseek.settings.web.port;
  media = config.lab.storage.mounts.media.mountpoint;
  music = config.lab.storage.mounts.music.mountpoint;
  authUrl = (topo.provider "auth-server").url;
  authHost = lib.removePrefix "https://" authUrl;
  edge = (topo.provider "edge").endpoint;
  # the authentik app slug, which also names the issuer path
  oidcSlug = "reseek";
  oidcClientId = "reseek";
  oidcSecret = "reseek/oidc/client_secret";
in {
  imports = [inputs.reseek.nixosModules.default];

  options.lab.arrStack.reseek = {
    enable = lib.mkEnableOption "reseek, a soulseek daemon with a web ui, in the vpn netns";

    soulseekPort = lib.mkOption {
      type = lib.types.port;
      description = ''
        reseek's soulseek listen port, a second port forwarded by the VPN provider

        without it peers that are also firewalled can't reach this client at all.
      '';
    };
  };

  config = lib.mkIf cfg.reseek.enable {
    assertions = [
      {
        assertion = authUrl != null;
        message = "arr-stack: reseek signs in through authentik's oidc, and this site has no auth server";
      }
    ];

    sops.secrets = {
      "reseek/soulseek/username" = {};
      "reseek/soulseek/password" = {};
      "reseek/admin/password" = {};
      ${oidcSecret} = {};
    };

    sops.templates = {
      # default root 0400: systemd reads EnvironmentFile as root
      "reseek.env" = {
        content = ''
          RESEEK_SLSK_USERNAME=${config.sops.placeholder."reseek/soulseek/username"}
          RESEEK_SLSK_PASSWORD=${config.sops.placeholder."reseek/soulseek/password"}
          RESEEK_PASSWORD=${config.sops.placeholder."reseek/admin/password"}
        '';
        restartUnits = ["reseek.service"];
      };

      # read by the daemon itself, so owned by its user. a provider set in a drop-in replaces
      # the whole provider table, so all of the provider is here rather than in settings
      "reseek-oidc.toml" = {
        owner = config.services.reseek.user;
        reloadUnits = ["reseek.service"];
        file = (pkgs.formats.toml {}).generate "reseek-oidc.toml" {
          web.authentication.oidc.authentik = {
            issuer = "${authUrl}/application/o/${oidcSlug}/";
            client_id = oidcClientId;
            client_secret = config.sops.placeholder.${oidcSecret};
            display_name = "Authentik";
            # the auth-client entry asks for no extra scopes, so authentik releases only these
            scopes = ["openid" "profile"];
            # every group the auth-client entry admits
            role_mapping = {
              administrator = ["sysadmin"];
              readwrite = ["arr_users"];
              readonly = ["local_users"];
            };
          };
        };
      };
    };

    # NFS keeps the numeric owner, so the uid has to match on every box that writes the share
    users.users.${config.services.reseek.user}.uid = 968;

    environment.persistence.main.directories = [config.services.reseek.dataDir];

    services.reseek = {
      enable = true;
      group = config.lab.media.group;
      environmentFile = config.sops.templates."reseek.env".path;
      extraConfigFiles = [config.sops.templates."reseek-oidc.toml".path];
      settings = {
        shares.directories = [music];
        # sidecars and analysis files that aren't music, regexes on the full local path
        shares.filters = [
          "\\.DS_Store$"
          "(^|/)\\._"
          "Thumbs\\.db$"
          "\\.asd$"
          "\\.json$"
          # picard's saved session at the share root
          "^${lib.escapeRegex music}/picard\\.mbps\\.gz$"
        ];
        directories = {
          downloads = "${media}/soulseek/downloads";
          incomplete = "${media}/soulseek/incomplete";
        };
        # the share index is restored from the last scan at start, and the library is on NFS,
        # whose changes made on the store send no notification
        flags.force_share_scan = true;
        soulseek = {
          listen_port = cfg.reseek.soulseekPort;
          # the VPN provider forwards the port, there is no router to ask
          port_mapping = false;
        };
        web = {
          # caddy on the edge hosts ends TLS
          https.disabled = true;
          external_url = "https://${host}";
          # caddy dials from its own box, and its X-Forwarded-Proto is what marks cookies Secure
          trusted_proxies = map (ip: "${ip}/32") (topo.provider "edge").ips;
          # the local login stays next to oidc until oidc is proven
          authentication.username = "admin";
        };
      };
    };

    lab.topology = {
      routes = [
        {
          inherit host;
          title = "reseek";
          port = webPort;
          # the netns port is DNAT'd and scoped by allowedIngress, not the input firewall
          openFirewall = false;
          # reseek signs users in itself through authentik's oidc, so no forward_auth
          middlewares = ["lan_only"];
        }
      ];

      provides = ["auth-client"];
      # the backchannel logout ends the reseek session with the authentik one
      publish.auth-client.oidc.${oidcSlug} = {
        title = "reseek";
        clientId = oidcClientId;
        clientSecret = oidcSecret;
        redirectUris = ["https://${host}/api/v0/auth/oidc/authentik/callback"];
        logout = {
          uri = "https://${host}/api/v0/auth/oidc/authentik/backchannel";
          method = "backchannel";
        };
        appGroup = "stealing";
        launchUrl = "https://${host}";
        accessGroups = ["sysadmin" "arr_users" "local_users"];
      };
    };

    vpnNamespaces.${netns} = {
      vpn.allowedTCPPorts = [cfg.reseek.soulseekPort];
      portMappings = [
        {
          from = webPort;
          to = webPort;
          protocol = "tcp";
        }
      ];
      # oidc discovery and token calls reach authentik through the edge over the LAN instead
      # of leaving through the tunnel and coming back in at the WAN address
      allowedEgress = [edge];
    };

    # the netns resolves through the VPN's public dns, which answers the WAN address for the
    # auth host. this is the site dns answer, and the netns reads the host's /etc/hosts
    networking.hosts.${edge} = [authHost];

    systemd.services.reseek = {
      # vpnConfinement already binds to the wg unit, `requires` is a redundant fail-closed guard
      requires = ["${netns}.service"];
      vpnConfinement = {
        enable = true;
        vpnNamespace = netns;
      };
      # don't race the automount and scan the empty mountpoint underneath
      unitConfig.RequiresMountsFor = [media music];
      # group-writable downloads for the rest of the media group, the module sets 0027
      serviceConfig.UMask = lib.mkForce "0002";
    };
  };
}
