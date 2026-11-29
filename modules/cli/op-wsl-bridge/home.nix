# serves the windows 1password ssh agent on the socket modules/cli/ssh expects. socat
# listens on it and hands each connection to npiperelay.exe, which speaks to the agent's
# named pipe
{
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
    # where `winget install albertony.npiperelay` puts it. the windows PATH isn't appended
    # (modules/platform/wsl), so it's named in full
    default = "/mnt/c/Users/${config.home.username}/AppData/Local/Microsoft/WinGet/Packages/albertony.npiperelay_Microsoft.Winget.Source_8wekyb3d8bbwe/npiperelay.exe";
    description = "path of npiperelay.exe as wsl sees it. socat splits the command on spaces, so the path can't hold one";
  };

  config.systemd.user.services.op-wsl-bridge = {
    Unit.Description = "1password ssh agent bridge to windows";
    Service = {
      ExecStart = bridge;
      Restart = "on-failure";
    };
    Install.WantedBy = ["default.target"];
  };
}
