{modules, ...}: {
  imports = [
    modules.profiles.workstation.home-wsl

    modules.cli.op-wsl-bridge.home
  ];

  my = {
    # the windows 1password app reads its own agent.toml, the one this writes is the copy
    # to keep it in step with
    ssh.opVaults = ["Private" "mesa" "homelab_DTW"];

    # npiperelay is installed through chocolatey here, and the windows profile lives on d:,
    # so the winget path the module defaults to doesn't exist
    opWslBridge.npiperelay = "/mnt/c/ProgramData/chocolatey/lib/npiperelay/tools/npiperelay.exe";

    # ssh-keygen through the bridged agent, so the 1password gui stays out of the closure
    git.sshSignProgram = null;
  };

  # hara gets its theme from stylix
  programs.helix.settings.theme = "catppuccin_mocha";

  # paws off!
  home.stateVersion = "26.05";
}
