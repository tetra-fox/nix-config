# what authentik registers for a client, keyed by app slug. a site host publishes its clients
# under the auth-client capability:
#   lab.topology.provides = ["auth-client"];
#   lab.topology.publish.auth-client.oidc.immich = {title = "Immich"; ...};
# and the auth host declares the ones with no nix module to publish from (appliances) in
# lab.authentik.clients. group names are the ones blueprints/groups.yaml creates
{lib}: let
  inherit (lib) mkOption types;

  app = {
    title = mkOption {
      type = types.str;
      description = "application name, also names its provider (\"Provider for <title>\")";
      example = "Immich";
    };
    appGroup = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "dashboard section, null for ungrouped";
      example = "Media";
    };
    launchUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        where the dashboard sends a user, null for the provider's guess

        an oauth provider guesses its first redirect uri. an ldap provider has none, and the
        dashboard hides an app without one.
      '';
    };
    openInNewTab = mkOption {
      type = types.bool;
      default = false;
    };
    accessGroups = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "groups the app admits, bound in this order. the tenant admits nobody to an app without a binding";
      example = ["immich_users"];
    };
  };

  oidc = {
    options =
      app
      // {
        clientId = mkOption {
          type = types.str;
          description = "the client id the service sends";
        };
        clientSecret = mkOption {
          type = types.str;
          description = "sops secret holding the client secret, decrypted on the auth host too";
          example = "immich/oidc/client_secret";
        };
        redirectUris = mkOption {
          type = types.listOf types.str;
          description = "redirect uris, strictly matched";
        };
        logout = mkOption {
          default = null;
          type = types.nullOr (types.submodule {
            options = {
              uri = mkOption {type = types.str;};
              method = mkOption {type = types.enum ["frontchannel" "backchannel"];};
            };
          });
          description = "where authentik ends the client's session when its own ends, null for nowhere";
        };
        scopes = mkOption {
          type = types.listOf (types.enum ["email" "entitlements"]);
          default = [];
          description = "scopes beyond openid and profile. profile carries every group, inherited ones included";
        };
        anyUser = mkOption {
          type = types.bool;
          default = false;
          description = "admit every signed-in user, after accessGroups";
        };
        entitlements = mkOption {
          type = types.attrsOf (types.listOf types.str);
          default = {};
          description = "roles inside the app -> the groups granted each. a client asking for the entitlements scope gets the names in its roles claim";
          example = {
            admin = ["sysadmin"];
            user = ["immich_users"];
          };
        };
      };
  };
in {
  options = {
    oidc = mkOption {
      type = types.attrsOf (types.submodule oidc);
      default = {};
      description = "oauth2 clients, each an authorization code provider and its application";
    };
    ldap = mkOption {
      type = types.attrsOf (types.submodule {options = app;});
      default = {};
      description = "ldap clients, each an ldap provider and its application. the site's ldap bind user is admitted to each";
    };
  };
}
