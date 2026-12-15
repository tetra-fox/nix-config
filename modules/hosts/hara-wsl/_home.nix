{homeManager}: {
  imports = [
    homeManager.workstation-wsl

    homeManager.op-wsl-bridge
  ];

  my = {
    # the windows 1password app reads its own agent.toml, the one this writes is the copy
    # to keep it in step with
    ssh.opVaults = ["Private" "mesa" "homelab_DTW"];

    # installed through chocolatey here
    opWslBridge.npiperelay = "/mnt/c/ProgramData/chocolatey/lib/npiperelay/tools/npiperelay.exe";

    # ssh-keygen through the bridged agent, so the 1password gui stays out of the closure
    git.sshSignProgram = null;
  };

  # hara gets its theme from stylix
  programs.helix.settings.theme = "catppuccin_mocha";

  # paws off!
  home.stateVersion = "26.05";
}
