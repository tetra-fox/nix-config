# download clients are db rows in the arrs, so reconcile.sh declares them via the api
{netns}: {
  config,
  lib,
  pkgs,
  ...
}: let
  vpn = config.vpnNamespaces.${netns};
  api = import ./_api.nix {inherit config lib pkgs netns;};

  sabKey = {
    credential = "sab-api-key";
    path = config.sops.secrets."sabnzbd/api_key".path;
  };

  # the category value must match a sabnzbd category / qbit label, both named after the arr
  clientsFor = arr: unit: let
    category.${api.libraryArrs.${arr}.library.categoryField} = arr;
  in [
    {
      name = "qBittorrent";
      schemaName = "qBittorrent";
      # schema template defaults to disabled
      top = {enable = true;};
      # same netns, qbit has LocalHostAuth off
      fields =
        {
          host = "127.0.0.1";
          port = config.services.qbittorrent.webuiPort;
        }
        // category;
    }
    {
      name = "SABnzbd";
      schemaName = "SABnzbd";
      top = {enable = true;};
      secretField = "apiKey";
      secretFile = api.credentialPath unit sabKey.credential;
      fields =
        {
          host = vpn.bridgeAddress;
          port = config.services.sabnzbd.settings.misc.port;
        }
        // category;
    }
  ];

  units =
    lib.mapAttrs' (arr: _: let
      unit = "${arr}-downloadclients";
    in
      lib.nameValuePair unit (api.reconcileUnit {
        inherit arr unit;
        description = "register download clients in ${arr} via api";
        after = ["${arr}.service" "recyclarr.service"];
        resource = "downloadclient";
        schemaKey = "implementationName";
        label = "download client";
        items = clientsFor arr unit;
        secret = sabKey;
      }))
    api.libraryArrs;
in {
  systemd.services = units;
  sops.secrets."sabnzbd/api_key".restartUnits = map (unit: "${unit}.service") (lib.attrNames units);
}
