# ❄️ nix-config

my needlessly complex nix(os) configuration

this flake follows the [dendritic pattern](https://github.com/mightyiam/dendritic)

## 🧩 modules

every `.nix` file under `modules/` is a flake-parts module, auto-imported by [import-tree](https://github.com/denful/import-tree). a file defines one feature as `flake.modules.<class>.<name>`. the classes are `nixos`, `darwin` and `homeManager`, plus `generic` for modules any class imports

one file names a feature across every class it applies to. `modules/platform/nix/nix.nix` defines `nixos.nix` and `darwin.nix`, and both import the shared half from `_common.nix`

import-tree skips files and directories prefixed with `_`. the feature beside them imports those by path

a feature that needs a flake input's module imports it itself through the file's `inputs` argument. input modules that features across the fleet write to are wired per class in `modules/hosts/common/common.nix`: home-manager for nixos and darwin, plus sops-nix, nix-topology and impermanence for nixos

### 🗂️ profiles

`modules/profiles/` holds the bundles hosts start from:

- `base`: the baseline under every host (nix, sshd, zsh, ...). `darwin.base` is the same baseline for macs (myputer), minus trim, which macos owns itself. sshd there is macos' own, hardened to fleet policy via an `sshd_config.d` drop-in
- `boot`: systemd-boot and lanzaboote, for hosts that bring their own bootloader
- `workstation`: `base` and `boot` plus interactive-use features (audio, fonts, dev tools, ...)
- `server`: `base` and `boot` plus what a headless proxmox vm needs (disko, impermanence, monitoring, ...)

`nixos.base-wsl` and `nixos.workstation-wsl` are the same baseline and terminal tooling for a nixos-wsl guest (hara-wsl), minus what windows owns (boot, dns, the desktop). `homeManager.workstation-wsl` is the matching home

a host declares itself in `modules/hosts/` and imports a profile:

```nix
# modules/hosts/<host>/<host>.nix
{config, ...}: let
  inherit (config.flake.modules) nixos homeManager;
in {
  easy-hosts.hosts.<host>.modules = [
    ({config, ...}: {
      imports = [nixos.workstation];
      home-manager.users.${config.lab.user}.imports = [(import ./_home.nix {inherit homeManager;})];
    })
  ];
}
```

a host adds single features next to the profile the same way (`nixos.steam`, `homeManager.steam`). a host named `<site>-<role>-NN` is a server of that site and gets the site's module from its name

## 🛠️ quirks

machine-specific configuration that doesn't fit as a module - hardware config, drive mounts, peripheral workarounds

lives beside the host as `modules/hosts/<host>/_quirks/` (or `_quirks.nix`). the host lists it in its own `easy-hosts.hosts.<host>.modules`

## 🗺️ topology

![main view](images/topology/main.svg)
