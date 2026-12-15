# how the on-host helpers reach the library arrs' api: over the netns address, with the arr's
# key and any other secret passed as credentials so they stay out of argv and the environment
{
  config,
  lib,
  pkgs,
  netns,
}: let
  cfg = config.lab.arrStack;
  vpn = config.vpnNamespaces.${netns};

  reconcile = pkgs.writeShellApplication {
    name = "arr-reconcile";
    runtimeInputs = [pkgs.curl pkgs.jq];
    text = builtins.readFile ./reconcile.sh;
  };
in rec {
  libraryArrs = lib.filterAttrs (_: arr: arr.library != null) (import ./_arrs.nix);

  url = arr: "http://${vpn.namespaceAddress}:${toString cfg.lanProxyPorts.${arr}}";
  baseUrl = arr: "${url arr}/api/v3";

  credentialPath = unit: cred: "/run/credentials/${unit}.service/${cred}";

  arrKeyCredential = arr: "${arr}-api-key";
  arrKeyLoad = arr: "${arrKeyCredential arr}:${config.sops.secrets."${arr}/api_key".path}";

  # a oneshot that reconciles one api resource of `arr` against `items` with reconcile.sh.
  # `secret` is the one extra credential the items' secretFile points at
  reconcileUnit = {
    arr,
    unit,
    description,
    after,
    resource,
    schemaKey,
    label,
    items,
    secret,
  }: {
    inherit description after;
    wants = ["${arr}.service"];
    wantedBy = ["multi-user.target"];
    environment = {
      BASE_URL = baseUrl arr;
      RESOURCE = resource;
      SCHEMA_KEY = schemaKey;
      LABEL = label;
      ARR_KEY_FILE = credentialPath unit (arrKeyCredential arr);
      ITEMS_FILE = pkgs.writeText "${unit}.json" (builtins.toJSON items);
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      LoadCredential = [
        (arrKeyLoad arr)
        "${secret.credential}:${secret.path}"
      ];
      ExecStart = lib.getExe reconcile;
    };
  };
}
