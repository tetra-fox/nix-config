{config, ...}: let
  inherit (config.flake.modules) nixos homeManager;
in {
  easy-hosts.hosts.hara.modules = [
    ({
      config,
      lib,
      pkgs,
      nixosConfigurations,
      ...
    }: let
      secret = name: config.sops.placeholder.${name};
      # hara belongs to no site. it sits on mesa's trusted VLAN and tunnels into fairlane, so it
      # reads each site's network facts off one of that site's resolvers
      mesa = nixosConfigurations.mesa-dns-01.config.lab;
      fairlane = nixosConfigurations.fairlane-dns-01.config.lab;
    in {
      imports = [
        nixos.workstation
        # defaults to secrets/hara.yaml
        nixos.sops

        nixos.drkonqi
        nixos.greetd
        nixos.hyprland
        nixos.kde
        nixos.nvidia
        nixos.ddcci
        nixos.piper
        # nixos.openrgb
        nixos.steam
        nixos.sunshine
        nixos.stylix
        nixos.ollama
      ];

      home-manager.users.${config.lab.user}.imports = [(import ./_home.nix {inherit homeManager;})];

      lab = {
        # nvidia doesn't hand the DDC/CI bus to ddcci_backlight, so force the attach
        ddcci.forceProbe = true;

        nvidia.exporter.enable = true;

        # steam.lighthouses = ["LHB-460730FA" "LHB-E0CEB24B"];
      };

      services.ollama.package = pkgs.ollama-cuda;

      # 125G of ram, and nix builds in /nix/var/nix/b not /tmp. the base profile's cleanOnBoot
      # is a no-op on a fresh tmpfs
      boot.tmp.useTmpfs = true;

      # /etc is an erofs image under a writable overlay at /.rw-etc/upper, which holds the state
      # nothing generates: ssh host keys, userborn's passwd/shadow, machine-id
      system.etc.overlay.enable = true;

      # sched_ext scheduler tuned for interactive and game threads under load
      services.scx-loader = {
        enable = true;
        config = {
          scheduler = "scx_lavd";
        };
      };

      # TODO: temporary
      hardware.nvidia-container-toolkit.enable = true;

      # named by permanent MAC so a PCI slot change can't rename them
      systemd.network.links = lib.mapAttrs' (name: mac:
        lib.nameValuePair "10-${name}" {
          matchConfig.PermanentMACAddress = mac;
          linkConfig.Name = name;
        }) {
        sfp0 = "b8:ce:f6:ea:ad:6c"; # ConnectX-4 Lx port 1
        sfp1 = "b8:ce:f6:ea:ad:6d"; # ConnectX-4 Lx port 2
        lan0 = "18:c0:4d:04:8f:eb"; # onboard igb
        wifi0 = "8c:c6:81:9e:a8:c2"; # iwlwifi
      };

      # each key in secrets/hara.yaml is one bare value, the files programs read are the templates
      sops.secrets = lib.genAttrs [
        "networkmanager/puppygirlplaypen/psk"
        "networkmanager/fairlane/private_key"
        "networkmanager/fairlane/preshared_key"
        "samba/passwords/tetra"
        "nix/github_token"
      ] (_: {});

      sops.templates = {
        "nm.env".content = ''
          PUPPYGIRLPLAYPEN_PSK=${secret "networkmanager/puppygirlplaypen/psk"}
          FAIRLANE_WG_PRIVATE_KEY=${secret "networkmanager/fairlane/private_key"}
          FAIRLANE_WG_PSK=${secret "networkmanager/fairlane/preshared_key"}
        '';
        "samba-credentials".content = ''
          username=${config.lab.user}
          password=${secret "samba/passwords/tetra"}
        '';
        "nix-access-tokens.conf" = {
          # flake evaluation runs as the user, so the user has to read it
          owner = config.lab.user;
          content = ''
            access-tokens = github.com=${secret "nix/github_token"}
          '';
        };
      };

      # a github token lifts the 60/hour unauthenticated api limit. !include skips a missing file
      nix.extraOptions = "!include ${config.sops.templates."nix-access-tokens.conf".path}";

      # samba shares on mesa-store-01, mounted at /mnt/mesa/<share>. fully qualified because only the
      # wired profile sets the mesa search domain
      fileSystems = lib.genAttrs' ["store" "music" "media"] (share:
        lib.nameValuePair "/mnt/mesa/${share}" {
          device = "//mesa-store-01.mesa.tetra.cool/${share}";
          fsType = "cifs";
          options = [
            "credentials=${config.sops.templates."samba-credentials".path}"
            "vers=3.1.1"
            # the server requires encryption
            "seal"
            "uid=${config.lab.user}"
            "gid=users"
            "nofail"
            # caps mount and unmount, so a dead store box can't hold up an access or a shutdown for
            # the default 90s
            "x-systemd.mount-timeout=10s"
            "x-systemd.automount"
            "x-systemd.idle-timeout=600"
            "_netdev"
          ];
        });

      networking = {
        networkmanager = {
          # prevent NM from autogenerating profiles, we declare them
          settings.main.no-auto-default = "*";

          ensureProfiles = {
            environmentFiles = [config.sops.templates."nm.env".path];

            profiles = {
              ethernet = {
                connection = {
                  id = "Ethernet";
                  type = "ethernet";
                  interface-name = "sfp0";
                };
                ipv4 = {
                  method = "manual";
                  address1 = "192.168.20.86/24,192.168.20.1";
                  # server-VLAN gateway, hara is on the trusted VLAN
                  dns = "${mesa.net.gateway};";
                  dns-search = "mesa.tetra.cool;";
                };
                ipv6.method = "auto";
              };

              puppygirlplaypen = {
                connection = {
                  id = "PuppygirlPlaypen";
                  type = "wifi";
                  interface-name = "wifi0";
                };
                wifi = {
                  ssid = "PuppygirlPlaypen";
                  mode = "infrastructure";
                };
                wifi-security = {
                  key-mgmt = "sae";
                  psk = "$PUPPYGIRLPLAYPEN_PSK";
                };
                ipv4.method = "auto";
                ipv6.method = "auto";
              };

              fairlane = {
                connection = {
                  id = "fairlane";
                  type = "wireguard";
                  interface-name = "fairlane";
                  autoconnect = false;
                };
                wireguard.private-key = "$FAIRLANE_WG_PRIVATE_KEY";
                "wireguard-peer.ftaCyjMGvM5td69yufR94zSL92ZxUiRrRRtJkfmC7wc=" = {
                  endpoint = "fairlane.tetra.cool:51820";
                  # split tunnel, so mesa stays reachable while it's up
                  allowed-ips = "${fairlane.net.siteCidr};";
                  # a symmetric key mixed into the handshake, so a recorded session stays sealed
                  # even once the curve25519 exchange can be broken
                  preshared-key = "$FAIRLANE_WG_PSK";
                  # 0: stored in the profile, not asked of a secret agent
                  preshared-key-flags = 0;
                };
                ipv4 = {
                  method = "manual";
                  # hara's address in the gateway's wireguard client subnet
                  address1 = "10.2.250.5/32";
                  dns = "${fairlane.bind.ha.vip};";
                  # a routing domain: only fairlane names go to its resolver, which answers with
                  # internal addresses
                  dns-search = "~${fairlane.site.domain};";
                };
                ipv6.method = "disabled";
              };
            };
          };
        };

        firewall.allowedUDPPorts = [51820];
      };

      # without the network it renders detached
      topology.self.interfaces.sfp0 = {
        network = "mesa-trusted-vlan";
        physicalConnections = [
          (config.lib.topology.mkConnection "tengigablort" "eth1")
        ];
      };

      # paws off!
      system.stateVersion = "25.11";
    })
    # hardware workarounds, apart from the host's own choices
    ./_quirks
  ];
}
