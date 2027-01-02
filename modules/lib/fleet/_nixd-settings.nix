# nixd settings shared by vscode and helix. nixd evaluates the `expr` strings from the flake
# root, so `./.` is the flake
{
  pkgs,
  osConfig,
}: let
  hostName = osConfig.networking.hostName;
  # a plain path copies the whole folder into the store, ignored files included. git+file takes tracked files only
  flakeRoot = "(builtins.getFlake \"git+file://\${builtins.toString ./.}\")";
  hostConfig =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "${flakeRoot}.darwinConfigurations.${hostName}"
    else "${flakeRoot}.nixosConfigurations.${hostName}";
  classOptions =
    if pkgs.stdenv.hostPlatform.isDarwin
    then {darwin.expr = "${hostConfig}.options";}
    else {nixos.expr = "${hostConfig}.options";};
in {
  nixpkgs.expr = "import ${flakeRoot}.inputs.nixpkgs { }";
  options =
    classOptions
    // {
      home-manager.expr = "${hostConfig}.options.home-manager.users.type.getSubOptions []";
    };
}
