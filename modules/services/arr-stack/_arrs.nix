# every arr once. uids are pinned because NFS keeps the numeric owner, so they have to match on
# every box that writes the share. `library` is null for prowlarr, which manages no library: no
# download clients, no quality profiles, and arr-stack.nix runs it from its own unit
{
  sonarr = {
    uid = 274;
    # the same api fields, named differently per arr
    library = {
      categoryField = "tvCategory";
      importEvent = "onImportComplete";
    };
  };
  radarr = {
    uid = 275;
    library = {
      categoryField = "movieCategory";
      importEvent = "onDownload";
    };
  };
  prowlarr = {
    uid = 276;
    library = null;
  };
}
