{netns}: {
  config,
  lib,
  pkgs,
  ...
}: let
  api = import ./_api.nix {inherit config lib pkgs netns;};

  managedNames = (import ./_profiles.nix).names;
  managedFile = pkgs.writeText "managed-profiles.json" (builtins.toJSON managedNames);

  cleanup = pkgs.writeShellApplication {
    name = "arr-cleanup-profiles";
    runtimeInputs = [pkgs.curl pkgs.jq];
    text = builtins.readFile ./cleanup-profiles.sh;
  };

  units =
    lib.mapAttrs' (arr: _: let
      unit = "${arr}-cleanup-profiles";
    in
      lib.nameValuePair unit {
        description = "delete unmanaged quality profiles from ${arr}";
        environment = {
          APP = arr;
          BASE_URL = api.baseUrl arr;
          ARR_KEY_FILE = api.credentialPath unit (api.arrKeyCredential arr);
          MANAGED_FILE = managedFile;
        };
        serviceConfig = {
          Type = "oneshot";
          LoadCredential = [(api.arrKeyLoad arr)];
          ExecStart = lib.getExe cleanup;
        };
      })
    api.libraryArrs;
in {
  systemd.services =
    units
    // {
      # not wantedBy: that would pull a full recyclarr run into every boot and switch
      recyclarr.onSuccess = map (unit: "${unit}.service") (lib.attrNames units);
    };
}
