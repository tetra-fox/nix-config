{inputs, ...}: {
  flake.modules.homeManager.claude-code = {
    lib,
    pkgs,
    ...
  }: {
    imports = [inputs.agent-skills.homeManagerModules.default];

    home.packages = [pkgs.claude-code];

    home.file.".claude/CLAUDE.md".source = ./CLAUDE.md;

    programs.agent-skills = {
      enable = true;

      sources = {
        local.path = ./skills;
        mattpocock = {
          input = "mattpocock-skills";
          subdir = "skills/productivity";
        };
        emil = {
          input = "emilkowalski-skills";
          subdir = "skills";
        };
        ponytail = {
          input = "ponytail";
          subdir = "skills";
        };
        cloudflare-security-audit = {
          input = "cloudflare-security-audit";
          subdir = "skills";
        };
        taste-skill = {
          input = "taste-skill";
          subdir = "skills";
          # its subskills/ are parts of the parent skill. the bundle can't link a skill inside another
          filter.maxDepth = 1;
        };
        unslop = {
          input = "unslop-skill";
          subdir = "skills";
        };
      };

      skills = {
        enableAll = ["local" "emil" "ponytail" "cloudflare-security-audit" "taste-skill" "unslop"];
        enable = ["grilling" "grill-me"];
      };

      targets.claude.enable = true;

      # claude code keeps its claude.ai-synced skills in skills/synced, the sync's --delete would wipe them
      excludePatterns = ["/synced"];
    };

    xdg = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      # claude-code re-registers its claude-cli:// handler when this file lacks Exec="<its store
      # path>", rewriting mimeapps.list under home-manager. this matches its check, so it never does
      dataFile."applications/claude-code-url-handler.desktop".text = ''
        [Desktop Entry]
        Name=Claude Code URL Handler
        Comment=Handle claude-cli:// deep links for Claude Code
        Exec="${pkgs.claude-code}/bin/.claude-wrapped" --handle-uri %u
        Type=Application
        NoDisplay=true
        MimeType=x-scheme-handler/claude-cli;
      '';
      mimeApps.defaultApplications."x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
    };
  };
}
