# the blueprints authentik applies, rendered from the site's routes and its clients
{
  config,
  lib,
  pkgs,
  topo,
  # oidc and ldap, the ones this host declares and the ones its site publishes
  clients,
  ldapBaseDn,
}: let
  cfg = config.lab.authentik;

  # a proxy provider, application and group binding per forward_auth route, all served
  # by the embedded outpost. blueprints never delete what they stop declaring, so a
  # route that drops forward_auth leaves its app behind, detached from the outpost
  forwardAuthApps = map (r: rec {
    inherit (r) host appGroup;
    title =
      if r.title != null
      then r.title
      else lib.head (lib.splitString "." r.host);
    slug = lib.replaceStrings [" "] ["-"] (lib.toLower title);
  }) (lib.filter (r: lib.elem "forward_auth" r.middlewares) topo.routesInSite);
  q = builtins.toJSON;

  # an application per client, admitting its access groups in list order
  appEntries = slug: c: ''
    - model: authentik_core.application
      id: app-${slug}
      identifiers: { slug: ${q slug} }
      attrs:
        name: ${q c.title}
    ${lib.optionalString (c.appGroup != null) "    group: ${q c.appGroup}\n"}${lib.optionalString c.openInNewTab "    open_in_new_tab: true\n"}    provider: !KeyOf provider-${slug}
    ${lib.optionalString (c.launchUrl != null) "    meta_launch_url: ${q c.launchUrl}\n"}${groupBindings "app-${slug}" c.accessGroups}'';

  groupBindings = target: groups:
    lib.concatImapStrings (i: group: ''
      - model: authentik_policies.policybinding
        identifiers: { target: !KeyOf ${target}, group: !Find [authentik_core.group, [name, ${q group}]] }
        attrs: { order: ${toString (i - 1)} }
    '')
    groups;

  # every client does an authorization code login. the secret is spliced in rather than read
  # through !Env: authentik applies a blueprint only when its file changes, so an !Env secret
  # never reaches it after the first apply, while a new spliced value means a new hash
  oidcEntries = slug: c: ''
    - model: authentik_providers_oauth2.oauth2provider
      id: provider-${slug}
      identifiers: { name: ${q "Provider for ${c.title}"} }
      attrs:
        authorization_flow: !Find [authentik_flows.flow, [slug, default-provider-authorization-implicit-consent]]
        invalidation_flow: !Find [authentik_flows.flow, [slug, default-provider-invalidation-flow]]
        client_type: confidential
        client_id: ${q c.clientId}
        client_secret: ${q config.sops.placeholder.${c.clientSecret}}
        redirect_uris:
    ${lib.concatMapStrings (url: "      - { matching_mode: strict, url: ${q url} }\n") c.redirectUris}${lib.optionalString (c.logout != null) "    logout_uri: ${q c.logout.uri}\n    logout_method: ${c.logout.method}\n"}    grant_types: [authorization_code, refresh_token]
        access_token_validity: minutes=5
        refresh_token_threshold: hours=1
        # generated once through the api (10 years), the key itself stays out of the repo
        signing_key: !Find [authentik_crypto.certificatekeypair, [name, oidc-signing]]
        property_mappings:
          - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-openid]]
    ${lib.optionalString (lib.elem "email" c.scopes) "      - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-email]]\n"}      - !KeyOf profile
    ${lib.optionalString (lib.elem "entitlements" c.scopes) "      - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-entitlements]]\n"}${appEntries slug c}${lib.optionalString c.anyUser ''
      - model: authentik_policies.policybinding
        identifiers: { target: !KeyOf app-${slug}, policy: !KeyOf any-user }
        attrs: { order: ${toString (lib.length c.accessGroups)} }
    ''}${lib.concatStrings (lib.mapAttrsToList (name: groups: ''
        - model: authentik_core.applicationentitlement
          id: ${q "entitlement-${slug}-${name}"}
          identifiers: { app: !KeyOf app-${slug}, name: ${q name} }
        ${groupBindings "entitlement-${slug}-${name}" groups}'')
      c.entitlements)}'';

  # a sops template, for the spliced secrets
  oidcProvidersBlueprint = ''
    version: 1
    metadata:
      name: oidc-providers
    entries:
    # the stock profile mapping's groups claim lists direct memberships only, so a client
    # would never see a group inherited through superadmin or sysadmin
    - model: authentik_providers_oauth2.scopemapping
      id: profile
      identifiers: { name: profile with inherited groups }
      attrs:
        scope_name: profile
        description: General Profile Information
        expression: |
          avatar = request.user.avatar
          return delete_none_values({
              "name": request.user.name,
              "given_name": ak_obj_attr(request.user, "given_name", "name"),
              "family_name": ak_obj_attr(request.user, "family_name"),
              "preferred_username": request.user.username,
              "nickname": request.user.username,
              "groups": [group.name for group in request.user.all_groups()],
              "picture": avatar if avatar and not avatar.startswith("data:") else None,
          })
    # the tenant's core_default_app_access flag is off (set through the api, it isn't
    # blueprintable), so an app with no binding admits nobody. an anyUser client binds this
    - model: authentik_policies_expression.expressionpolicy
      id: any-user
      identifiers: { name: any-authenticated-user }
      attrs:
        expression: |
          return request.user.is_authenticated
    ${lib.concatStrings (lib.mapAttrsToList oidcEntries clients.oidc)}'';

  forwardAuthEntries = a: ''
    - model: authentik_providers_proxy.proxyprovider
      id: provider-${a.slug}
      identifiers: { name: ${q "Provider for ${a.title}"} }
      attrs:
        mode: forward_single
        external_host: ${q "https://${a.host}"}
        authorization_flow: !Find [authentik_flows.flow, [slug, default-provider-authorization-implicit-consent]]
        invalidation_flow: !Find [authentik_flows.flow, [slug, default-provider-invalidation-flow]]
    - model: authentik_core.application
      id: app-${a.slug}
      identifiers: { slug: ${q a.slug} }
      attrs: { name: ${q a.title}, group: ${q a.appGroup}, provider: !KeyOf provider-${a.slug} }
    - model: authentik_policies.policybinding
      identifiers:
        target: !KeyOf app-${a.slug}
        group: !Find [authentik_core.group, [name, ${q cfg.forwardAuthGroup}]]
      attrs: { order: 0 }
  '';
  forwardAuthBlueprint = pkgs.writeText "forward-auth.yaml" ''
    version: 1
    metadata:
      name: forward-auth
    entries:
    ${lib.concatMapStrings forwardAuthEntries forwardAuthApps}
    - model: authentik_outposts.outpost
      identifiers: { managed: goauthentik.io/outposts/embedded }
      attrs:
        providers:
    ${lib.concatMapStrings (a: "      - !KeyOf provider-${a.slug}\n") forwardAuthApps}'';

  # the bind user is bound to the app directly rather than through an access group, which a
  # client's user search may filter on
  ldapEntries = slug: c: ''
    - model: authentik_providers_ldap.ldapprovider
      id: provider-${slug}
      identifiers: { name: ${q "Provider for ${c.title}"} }
      attrs:
        base_dn: ${q ldapBaseDn}
        authorization_flow: !Find [authentik_flows.flow, [slug, ldap-bind]]
        bind_mode: direct
        search_mode: direct
        mfa_support: false
    ${appEntries slug c}- model: authentik_policies.policybinding
      identifiers:
        target: !KeyOf app-${slug}
        user: !Find [authentik_core.user, [username, ${q cfg.ldapBindUser}]]
      attrs: { order: 10 }
  '';
  ldapBlueprint = pkgs.writeText "ldap.yaml" ''
    version: 1
    metadata:
      name: ldap
    entries:
    ${lib.concatStrings (lib.mapAttrsToList ldapEntries clients.ldap)}'';

  # both ldap credentials set from sops, so neither originates in the admin ui. spliced in
  # like the oidc secrets. the outpost was made in the admin ui, and authentik names its api
  # token and service account after its pk. a token entry needs user and intent even to update it
  ldapOutpostPk = "9a18bf25-4a1a-40bc-b61f-d82b99648e71";
  ldapSecretsBlueprint = ''
    version: 1
    metadata:
      name: ldap-secrets
    entries:
    - model: authentik_core.token
      identifiers: { identifier: ${q "ak-outpost-${ldapOutpostPk}-api"} }
      attrs:
        intent: api
        expiring: false
        user: !Find [authentik_core.user, [username, ${q "ak-outpost-${lib.replaceStrings ["-"] [""] ldapOutpostPk}"}]]
        key: ${q config.sops.placeholder."authentik/ldap_outpost/token"}
    - model: authentik_core.token
      identifiers: { identifier: ldap-bind }
      attrs:
        user: !Find [authentik_core.user, [username, ${q cfg.ldapBindUser}]]
        intent: app_password
        expiring: false
        key: ${q config.sops.placeholder."jellyfin/ldap/bind_password"}
    # the app password authentik made with the service account, replaced by ldap-bind
    - model: authentik_core.token
      identifiers: { identifier: ${q "service-account-${cfg.ldapBindUser}-password"} }
      state: absent
  '';

  # the folders users sit under in the admin ui. authentik keeps its outpost accounts
  # under goauthentik.io/outposts and resets that path itself
  usersPath = "${config.lab.site.domain}/users";
  pathsBlueprint = pkgs.writeText "paths.yaml" ''
    version: 1
    metadata:
      name: paths
    entries:
    - model: authentik_stages_user_write.userwritestage
      identifiers: { name: enroll-user-write }
      attrs: { user_path_template: ${q usersPath} }
    - model: authentik_core.user
      identifiers: { username: ${q cfg.ldapBindUser} }
      attrs: { path: ${q "${config.lab.site.domain}/service-accounts"} }
  '';

  # ./assets is mounted read-only at this path under the server's file storage root
  # (/data/media/public), so file fields name it relative to that. an app picks up
  # assets/icons/<slug>.svg by its file name
  assetsDir = "repo";
  assetsBlueprint = pkgs.writeText "assets.yaml" ''
    version: 1
    metadata:
      name: assets
    entries:
    - model: authentik_brands.brand
      identifiers: { default: true }
      attrs:
        branding_logo: /static/dist/assets/icons/icon_left_brand.svg
        branding_favicon: /static/dist/assets/icons/icon_pride_trans.png
        branding_default_flow_background: ${q "${assetsDir}/background.png"}
        branding_custom_css: ${q (builtins.readFile ./assets/custom.css)}
    ${lib.concatMapStrings (icon: ''
      - model: authentik_core.application
        identifiers: { slug: ${q (lib.removeSuffix ".svg" icon)} }
        attrs: { meta_icon: ${q "${assetsDir}/icons/${icon}"} }
    '') (lib.attrNames (builtins.readDir ./assets/icons))}'';

  # copied, not symlinked: links into the store don't resolve inside the container
  blueprintsDir = pkgs.runCommand "authentik-blueprints" {nativeBuildInputs = [pkgs.yq-go];} ''
    mkdir $out
    cp ${./blueprints}/*.yaml $out/
    cp ${forwardAuthBlueprint} $out/forward-auth.yaml
    cp ${ldapBlueprint} $out/ldap.yaml
    cp ${pathsBlueprint} $out/paths.yaml
    cp ${assetsBlueprint} $out/assets.yaml
    for f in $out/*.yaml; do yq e . "$f" > /dev/null; done
    # mounted from its sops template, checked with the placeholders in
    yq e . ${pkgs.writeText "oidc-providers.yaml" oidcProvidersBlueprint} > /dev/null
    # authentik escapes these when it embeds the brand css and never unescapes them
    if grep -n '[>&]' ${./assets/custom.css}; then
      echo "custom.css: > and & break once authentik embeds it" >&2
      exit 1
    fi
  '';
in {
  inherit assetsDir blueprintsDir oidcProvidersBlueprint ldapSecretsBlueprint;
  forwardAuthSlugs = map (a: a.slug) forwardAuthApps;
}
