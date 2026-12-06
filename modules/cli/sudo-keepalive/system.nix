# a system package rather than a shell function, so it works under any shell
{pkgs, ...}: {
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "sudo-keepalive";
      # sudo comes from the system PATH, only the system sudo is setuid
      runtimeInputs = [pkgs.coreutils];
      text = builtins.readFile ./_sudo-keepalive.sh;
    })
  ];
}
