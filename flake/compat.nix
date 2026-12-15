# transition shim for the dendritic migration. registers every legacy face under its final
# flake.modules name, and rebuilds the `modules` specialArg on top of those registrations,
# so converted and legacy files can import each other either way.
# TODO: delete once nothing takes the `modules` arg
{
  lib,
  inputs,
  config,
  ...
}: let
  tree = inputs.haumea.lib.load {
    src = ../modules;
    loader = inputs.haumea.lib.loaders.path;
  };

  # reached from darwin as well as nixos
  generic = [
    "platform.fleet.accounts"
    "cli.zsh.system"
    "cli.nix-purge.system"
    "cli.sudo-keepalive.system"
    "cli.yazi.system"
    "platform.nixpkgs.system"
    "toolsets.net.system"
  ];

  faceNames = lib.attrNames (facesOf "");

  facesOf = base: {
    system = {
      class = "nixos";
      name = base;
    };
    home = {
      class = "homeManager";
      name = base;
    };
    darwin = {
      class = "darwin";
      name = base;
    };
    wsl = {
      class = "nixos";
      name = "${base}-wsl";
    };
    home-wsl = {
      class = "homeManager";
      name = "${base}-wsl";
    };
    home-common = {
      class = "homeManager";
      name = "${base}-common";
    };
    accounts = {
      class = "nixos";
      name = "accounts";
    };
    registry = {
      class = "nixos";
      name = "${base}-registry";
    };
    blackbox = {
      class = "nixos";
      name = "${base}-blackbox";
    };
    unifi = {
      class = "nixos";
      name = "${base}-unifi";
    };
    options = {
      class = "nixos";
      name = "${base}-options";
    };
    proxmox-vm = {
      class = "nixos";
      name = "${base}-proxmox-vm";
    };
    default = {
      class = "nixos";
      name = base;
    };
  };

  # null for entries that are not faces (helpers, data, nested dirs). those pass through as paths
  target = cat: dir: face: let
    base =
      if cat == "toolsets"
      then "tools-${dir}"
      else dir;
    t = (facesOf base).${face} or null;
  in
    if t == null
    then null
    else if lib.elem "${cat}.${dir}.${face}" generic
    then t // {class = "generic";}
    else t;

  features = removeAttrs tree ["sites"];

  registrations = lib.concatLists (lib.mapAttrsToList (cat: dirs:
    lib.concatLists (lib.mapAttrsToList (dir: faces:
      # a converted dir registers itself, its <dir>.nix is no legacy face
        lib.optionals (!(faces ? ${dir})) (lib.concatLists (lib.mapAttrsToList (face: path: let
          t = target cat dir face;
        in
          lib.optional (t != null && lib.isPath path) (t // {inherit path;}))
        faces)))
    dirs))
  features);

  names = map (r: "${r.class}.${r.name}") registrations;

  # a converted feature (<dir>/<dir>.nix exists) keeps its legacy face names, resolved to
  # whatever it registers, so unconverted importers don't change with it
  convertedFaces = cat: dir:
    lib.listToAttrs (lib.concatMap (face: let
      t = target cat dir face;
    in
      lib.optional (t != null && config.flake.modules ? ${t.class} && config.flake.modules.${t.class} ? ${t.name})
      (lib.nameValuePair face config.flake.modules.${t.class}.${t.name}))
    faceNames);
in {
  flake.modules = lib.foldl' lib.recursiveUpdate {} (map (r: {${r.class}.${r.name} = r.path;}) (
    if lib.length (lib.unique names) == lib.length names
    then registrations
    else throw "compat: two legacy faces map to one flake.modules name: ${toString names}"
  ));

  _module.args.legacyModules =
    {inherit (tree) sites;}
    // lib.mapAttrs (cat:
      lib.mapAttrs (dir: entries:
        if entries ? ${dir}
        then removeAttrs entries [dir] // convertedFaces cat dir
        else
          lib.mapAttrs (face: value: let
            t = target cat dir face;
          in
            if t != null && lib.isPath value
            then config.flake.modules.${t.class}.${t.name}
            else value)
          entries))
    features;
}
