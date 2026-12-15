{
  config,
  topo,
  ...
}: let
  authUrl = (topo.provider "auth-server").url;
  # not a secret
  clientId = "Wn5qil44lN5vTsbO7qDzpjl34ZB0oK2tzD3UrOaE";
  stats = "https://stats.${config.lab.site.domain}";
in {
  sops.secrets."grafana/oidc/client_secret" = {
    owner = "grafana";
    group = "grafana";
    restartUnits = ["grafana.service"];
  };

  # prometheus re-reads password_file on every scrape, so no restart
  sops.secrets."reseek/metrics/password".owner = "prometheus";

  lab = {
    topology = {
      provides = ["auth-client"];
      # open to every user, the role mapping makes anyone outside superadmin and sysadmin a Viewer
      publish.auth-client.oidc.grafana = {
        title = "Grafana";
        inherit clientId;
        clientSecret = "grafana/oidc/client_secret";
        redirectUris = ["${stats}/login/generic_oauth"];
        logout = {
          uri = "${stats}/logout";
          method = "frontchannel";
        };
        scopes = ["email" "entitlements"];
        appGroup = "puting";
        anyUser = true;
        entitlements = {
          GrafanaAdmin = ["superadmin"];
          Admin = ["sysadmin"];
        };
      };
    };

    monitoring = {
      # needs telegram/bot_token and telegram/chat_id in this host's sops file
      telegram.enable = true;

      extraScrapeConfigs = [
        {
          # reseek runs in mesa-svc-01's vpn netns, reachable only through the edge's caddy
          job_name = "reseek";
          scheme = "https";
          metrics_path = "/metrics";
          basic_auth = {
            username = "prometheus";
            password_file = config.sops.secrets."reseek/metrics/password".path;
          };
          static_configs = [
            {
              targets = ["reseek.${config.lab.site.domain}"];
              labels.instance = "mesa-svc-01";
            }
          ];
        }
      ];
    };
  };

  services.grafana.settings = {
    auth.disable_login_form = true;

    "auth.generic_oauth" = {
      enabled = true;
      name = "Authentik";
      icon = "signin";
      allow_sign_up = true;
      allow_assign_grafana_admin = true;
      client_id = clientId;
      client_secret = "$__file{${config.sops.secrets."grafana/oidc/client_secret".path}}";
      scopes = "openid email profile entitlements";
      auth_url = "${authUrl}/application/o/authorize/";
      token_url = "${authUrl}/application/o/token/";
      api_url = "${authUrl}/application/o/userinfo/";
      signout_redirect_url = "${authUrl}/application/o/grafana/end-session/";
      login_attribute_path = "preferred_username";
      email_attribute_name = "email";
      # every authentik user gets in. grafana's application entitlements (GrafanaAdmin,
      # Admin) arrive as `roles`, anyone with neither is a read-only Viewer
      role_attribute_path = "contains(roles || `[]`, 'GrafanaAdmin') && 'GrafanaAdmin' || contains(roles || `[]`, 'Admin') && 'Admin' || 'Viewer'";
    };
  };
}
