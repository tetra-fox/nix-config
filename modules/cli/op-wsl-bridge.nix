# serves the windows 1password ssh agent on 1password's linux socket path, where ssh looks.
# npiperelay.exe speaks to the agent's named pipe
{
  flake.modules.homeManager.op-wsl-bridge = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.my.opWslBridge;
    socket = "${config.home.homeDirectory}/.1password/agent.sock";

    bridge = pkgs.writeShellScript "op-wsl-bridge" ''
      ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg (dirOf socket)}
      exec ${pkgs.socat}/bin/socat \
        ${lib.escapeShellArg "UNIX-LISTEN:${socket},fork,unlink-early,mode=600"} \
        ${lib.escapeShellArg "EXEC:${cfg.npiperelay} -ei -s //./pipe/openssh-ssh-agent,nofork"}
    '';
  in {
    options.my.opWslBridge.npiperelay = lib.mkOption {
      type = lib.types.str;
      # where it lands depends on the windows installer (winget, chocolatey), so the host says
      description = ''
        full path of npiperelay.exe as wsl sees it

        the windows PATH isn't appended, so a bare name does not resolve. socat splits the
        command on spaces, so the path can't hold one.
      '';
      example = "/mnt/c/ProgramData/chocolatey/lib/npiperelay/tools/npiperelay.exe";
    };

    config.systemd.user.services.op-wsl-bridge = {
      Unit.Description = "1password ssh agent bridge to windows";
      Service = {
        ExecStart = bridge;
        Restart = "on-failure";
      };
      Install.WantedBy = ["default.target"];
    };
  };
}
