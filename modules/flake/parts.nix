# the flake-parts frame: the module classes, the host builder and the systems
{inputs, ...}: {
  imports = [
    inputs.flake-parts.flakeModules.modules
    inputs.easy-hosts.flakeModule
  ];

  systems = [
    "x86_64-linux"
    "aarch64-linux"
    "aarch64-darwin"
  ];
}
