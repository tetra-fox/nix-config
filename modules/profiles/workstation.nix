{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.modules) nixos darwin homeManager generic;

  # the cli home every workstation shares. gui homes add fonts and the editor on top
  common = {
    config,
    pkgs,
    ...
  }: {
    imports = [
      homeManager.base

      homeManager.claude-code
      homeManager.direnv
      homeManager.fastfetch
      homeManager.git
      homeManager.helix
      homeManager.nh
      homeManager.sops
      homeManager.ssh
      homeManager.yazi
    ];

    my.git.identity = {
      name = config.home.username;
      email = "me@tetra.cool";
      # the 1password ssh signing key, not shared/keyring/tetra.pub
      signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHseoQ278Qrc45S8MUE8vwXnmdxd8OiWXViK0yHYYELz";
    };

    home.packages = with pkgs; [
      rustup
      pnpm
      nodejs
      python3
      sqlite
      gh
      alejandra
      ffmpeg
      yt-dlp
    ];
  };
in {
  flake.modules = {
    nixos.workstation = {
      config,
      lib,
      pkgs,
      ...
    }: {
      imports = [
        nixos.base
        nixos.boot

        nixos.monitoring

        nixos.tools-disk
        nixos.tools-hardware
        generic.tools-net
        nixos.tools-observe

        nixos.ableton-live
        nixos.avahi
        nixos.bluetooth
        nixos.smartctl
        nixos.podman
        nixos.obs-studio
        nixos.onepassword
        nixos.pipewire
        nixos.pipewire-rnnoise
        nixos.udiskie
        nixos.nix-index
        generic.yazi
      ];

      # loopback grafana at http://localhost:3000 as a resource monitor
      lab.monitoring.local.enable = lib.mkDefault true;

      users.users.${config.lab.user} = {
        isNormalUser = true;
        # video: backlight brightness nodes. dialout: usb serial for flashing microcontrollers,
        # uaccess doesn't tag tty devices
        extraGroups = ["networkmanager" "video" "dialout"];
      };

      time.timeZone = "America/Los_Angeles";

      networking.networkmanager = {
        enable = true;
        # per-link dns, so a vpn's resolver only answers for the vpn
        dns = "systemd-resolved";
        # nixpkgs ships connectivity checking off, so applets report false "limited connectivity"
        settings.connectivity = {
          uri = "http://fedoraproject.org/static/hotspot.txt";
          response = "OK";
          interval = 300;
        };
      };

      services = {
        printing.enable = true;
        fwupd.enable = true;
      };

      programs = {
        dconf.enable = true;
        # prebuilt FHS binaries (vscode extensions, steam tools) want /lib64/ld-linux
        nix-ld = {
          enable = true;
          libraries = with pkgs; [
            glibc
            libx11
            libxcursor
            libxrandr
            libxi
            libxext
            libxkbcommon
            libGL
            vulkan-loader
            wayland
            fontconfig
            freetype
            alsa-lib
            pipewire
          ];
        };
      };

      environment.systemPackages = with pkgs; [
        rclone

        git
      ];
    };

    # the workstation's terminal half for a nixos-wsl guest. windows owns the desktop, the
    # network and the hardware
    nixos.workstation-wsl = {
      config,
      lib,
      pkgs,
      ...
    }: {
      imports = [
        nixos.base-wsl

        generic.tools-net
        nixos.tools-observe

        nixos.ollama
        nixos.podman
        nixos.nix-index
        generic.yazi
      ];

      # usb serial devices attached through usbip, uaccess doesn't tag tty devices
      users.users.${config.lab.user}.extraGroups = ["dialout"];

      time.timeZone = "America/Los_Angeles";

      # the windows editor's remote server and other prebuilt FHS binaries want /lib64/ld-linux.
      # the module's default library set covers them
      programs.nix-ld.enable = true;

      # nvidia-smi from the windows driver runs through nix-ld and dlopens libnvidia-ml, which
      # nixos-wsl links into /run/opengl-driver/lib. nix-ld.libraries only takes store packages,
      # so the module's own path is restated with the driver dir after it
      environment.sessionVariables.NIX_LD_LIBRARY_PATH = lib.mkForce [
        "/run/current-system/sw/share/nix-ld/lib"
        "/run/opengl-driver/lib"
      ];

      environment.systemPackages = with pkgs; [
        rclone

        git

        # lsusb, to see what usbipd-win attached
        usbutils
      ];
    };

    darwin.workstation = {
      imports = [
        darwin.base

        generic.tools-net

        darwin.nh
        generic.yazi
      ];
    };

    homeManager = {
      workstation-common = common;

      workstation = {pkgs, ...}: let
        # obsidian's git plugin runs the vault's sops clean/smudge filter with obsidian's PATH
        obsidian-with-sops = pkgs.symlinkJoin {
          name = "obsidian-with-sops";
          paths = [pkgs.obsidian];
          nativeBuildInputs = [pkgs.makeWrapper];
          postBuild = ''
            wrapProgram $out/bin/obsidian \
              --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.sops pkgs.age]}
          '';
        };

        # TODO: remove when gtk3 stops mixing shm and egl commits on one surface
        orca-slicer-no-dmabuf = pkgs.symlinkJoin {
          name = "orca-slicer-no-dmabuf";
          paths = [pkgs.orca-slicer];
          nativeBuildInputs = [pkgs.makeWrapper];
          postBuild = ''
            wrapProgram $out/bin/orca-slicer \
              --set WEBKIT_DISABLE_DMABUF_RENDERER 1
          '';
        };
      in {
        imports = [
          common

          homeManager.fonts
          homeManager.vscode

          homeManager.zen-browser
          homeManager.kitty
          homeManager.obs-studio
          homeManager.udiskie
          homeManager.discord
          homeManager.telegram
          homeManager.signal
          homeManager.vicinae
          homeManager.yip
          homeManager.artcraft
        ];

        my = {
          ssh.opVaults = ["Private" "mesa" "homelab_DTW"];

          # set here so the browser module works without the private nix-secrets input
          zen-browser.bookmarks = inputs.nix-secrets.lib.firefox-bookmarks;
        };

        dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

        home.packages = with pkgs; [
          ungoogled-chromium

          cinny-desktop

          vlc
          qview
          picard
          strawberry

          kicad
          freecad
          orca-slicer-no-dmabuf

          onlyoffice-desktopeditors
          obsidian-with-sops

          parsec-bin

          qbittorrent

          vulkan-tools
          imhex

          gcc
          gnumake

          alcom
          unityhub

          davinci-resolve

          dbeaver-bin
          lldb
        ];
      };

      # the cli home under wsl. the editor and fonts live on the windows side
      workstation-wsl = {
        lib,
        pkgs,
        ...
      }: {
        imports = [
          common

          homeManager.opencode
        ];

        # redhat.java finds the jdk through JAVA_HOME
        programs.java = {
          enable = true;
          package = pkgs.javaPackages.compiler.temurin-bin.jdk-25;
        };

        home.packages = with pkgs; [
          gcc
          gnumake
          lldb
          gdb

          # the tools modules/desktop/vscode/_languages point the editor at by store path. the
          # windows editor can't follow a path that moves on every rebuild, so it finds them on PATH
          actionlint
          caddy
          delve
          deno
          go
          gofumpt
          golangci-lint
          gopls
          just-lsp
          kdl-lsp
          lua-language-server
          nixd
          pyrefly
          ruff
          # over rustup's proxy of the same name, which needs the component added per toolchain
          (lib.hiPrio rust-analyzer)
          shellcheck
          shfmt
          taplo
          wgsl-analyzer
        ];
      };
    };
  };
}
