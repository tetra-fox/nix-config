{
  flake.modules.homeManager.git = {
    pkgs,
    lib,
    config,
    ...
  }: {
    options.my.git = {
      identity = {
        name = lib.mkOption {
          type = lib.types.str;
        };
        email = lib.mkOption {
          type = lib.types.str;
        };
        signingKey = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
      };

      sshSignProgram = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        # darwin runs the brew-cask 1password. the nixpkgs gui package is linux-only
        default =
          if pkgs.stdenv.hostPlatform.isDarwin
          then "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
          else lib.getExe' pkgs._1password-gui "op-ssh-sign";
        description = "gpg.ssh.program. null leaves git on ssh-keygen, which signs through SSH_AUTH_SOCK";
      };
    };

    config = let
      signingEnabled = config.my.git.identity.signingKey != null;
    in {
      # appends its store path after the cache helper, so the cache answers first
      programs.git-credential-oauth.enable = true;

      programs.git = {
        enable = true;
        lfs.enable = true;

        settings =
          {
            user =
              {
                name = config.my.git.identity.name;
                email = config.my.git.identity.email;
              }
              // lib.optionalAttrs signingEnabled {
                signingKey = config.my.git.identity.signingKey;
              };

            init.defaultBranch = "main";
            push.autoSetupRemote = true;
            pull.rebase = true;

            credential.helper = ["cache --timeout 21600"];
          }
          // lib.optionalAttrs signingEnabled {
            gpg = {
              format = "ssh";
            };

            commit = {
              gpgsign = true;
            };
          }
          // lib.optionalAttrs (signingEnabled && config.my.git.sshSignProgram != null) {
            "gpg \"ssh\"".program = config.my.git.sshSignProgram;
          };
      };
    };
  };
}
