# the library arrs tell jellyfin to rescan on import, upgrade and rename. they authenticate
# with jellyfin/api_key, which jellyfin-apikey writes into jellyfin's ApiKeys table first.
# the netns reaches only this host's services, over the veth bridge, so this needs jellyfin here
{netns}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  vpn = config.vpnNamespaces.${netns};
  api = import ./_api.nix {inherit config lib pkgs netns;};
  media = topo.provider "media";
  local = lib.elem "media" config.lab.topology.provides;
  inherit (media.facts) port;

  jellyfinKey = {
    credential = "jellyfin-api-key";
    path = config.sops.secrets."jellyfin/api_key".path;
  };

  # jellyfin api keys are db rows with no config hook
  apikey = pkgs.writeShellApplication {
    name = "jellyfin-apikey";
    runtimeInputs = [pkgs.sqlite];
    text = builtins.readFile ./jellyfin-apikey.sh;
  };

  notificationFor = arr: unit: [
    {
      name = "Jellyfin";
      schemaName = "MediaBrowser";
      top = {
        ${api.libraryArrs.${arr}.library.importEvent} = true;
        onUpgrade = true;
        onRename = true;
      };
      secretField = "apiKey";
      secretFile = api.credentialPath unit jellyfinKey.credential;
      fields = {
        host = vpn.bridgeAddress;
        inherit port;
        updateLibrary = true;
      };
    }
  ];

  units =
    lib.mapAttrs' (arr: _: let
      unit = "${arr}-jellyfin-notify";
    in
      lib.nameValuePair unit (api.reconcileUnit {
        inherit arr unit;
        description = "register jellyfin rescan notification in ${arr} via api";
        # the connection test the arr runs on save needs the key already in jellyfin
        after = ["${arr}.service" "jellyfin-apikey.service"];
        resource = "notification";
        schemaKey = "implementation";
        label = "notification";
        items = notificationFor arr unit;
        secret = jellyfinKey;
      }))
    api.libraryArrs;
in {
  warnings = lib.optional (media.hosts != [] && !local) ''
    arr-stack: jellyfin runs on ${lib.concatStringsSep ", " media.hosts}, which the vpn netns
    can't reach, so the arrs send it no rescan notifications
  '';

  sops.secrets = lib.mkIf local {
    "jellyfin/api_key".restartUnits = ["jellyfin-apikey.service"] ++ map (unit: "${unit}.service") (lib.attrNames units);
  };

  systemd.services = lib.mkIf local (units
    // {
      jellyfin-apikey = {
        description = "set the arrs' api key in jellyfin";
        after = ["jellyfin.service"];
        wants = ["jellyfin.service"];
        wantedBy = ["multi-user.target"];
        environment = {
          JELLYFIN_DB = "${config.services.jellyfin.dataDir}/data/jellyfin.db";
          KEY_NAME = "arr";
          KEY_FILE = api.credentialPath "jellyfin-apikey" jellyfinKey.credential;
        };
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = config.services.jellyfin.user;
          Group = config.services.jellyfin.group;
          LoadCredential = ["${jellyfinKey.credential}:${jellyfinKey.path}"];
          ExecStart = lib.getExe apikey;
        };
      };
    });

  # the arrs reach jellyfin from the netns over the veth bridge, both for the notify units'
  # connection test and for every rescan the notification sends
  networking.firewall.extraInputRules = lib.mkIf local ''
    ip saddr ${vpn.namespaceAddress} tcp dport ${toString port} accept
  '';
}
