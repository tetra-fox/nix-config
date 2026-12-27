set shell := ["bash", "-euo", "pipefail", "-c"]

caddy_file := "modules/services/caddy/caddy.nix"

# list available recipes
default:
    @just --list

# apply formatting
fmt:
    alejandra .

# check formatting
fmt-check:
    alejandra --check .

# lint with statix and deadnix
lint:
    statix check .
    deadnix --fail .

# run the gate for every push. ci.yml runs it through tetra-fox/ci's check.yml
ci: fmt-check lint fleet-test isolation

# assert the fleet discovery engine stays generic (modules/lib/fleet/_fleet-test.nix)
fleet-test:
    @out=$(nix eval --impure --raw --expr 'import ./modules/lib/fleet/_fleet-test.nix { lib = (builtins.getFlake (toString ./.)).inputs.nixpkgs.lib; }'); [ "$out" = ok ] || { echo "fleet-test: $out"; exit 1; }; echo "fleet-test: ok"

# list check names, space separated: `vm` for the modules/tests/vm VM tests, `isolation` for the per-feature evals
checks kind:
    @nix eval --raw .#checks.x86_64-linux --apply 'cs: toString (builtins.filter (n: (builtins.match "isolation-.*" n != null) == ("{{ kind }}" == "isolation")) (builtins.attrNames cs))'

# evaluate each flake.modules.nixos feature alone on a fixture host (modules/platform/fleet/_isolation.nix)
isolation:
    #!/usr/bin/env bash
    set -euo pipefail
    failed=()
    for c in $(just checks isolation); do
      nix build --no-link ".#checks.x86_64-linux.$c" || failed+=("$c")
    done
    if [ ${#failed[@]} -gt 0 ]; then
      echo "isolation: ${#failed[@]} failed: ${failed[*]}" >&2
      exit 1
    fi
    echo "isolation: ok"

# list every host's toplevel as a flake attribute path, in a JSON list. darwin evaluates on linux
hosts:
    @nix eval --impure --json --expr 'let f = builtins.getFlake (toString ./.); in map (n: "nixosConfigurations.${n}.config.system.build.toplevel") (builtins.attrNames f.nixosConfigurations) ++ map (n: "darwinConfigurations.${n}.system") (builtins.attrNames f.darwinConfigurations)'

# evaluate one of the paths `just hosts` lists down to its derivation
eval attr:
    nix eval --raw '.#{{ attr }}.drvPath'

# build one of the paths `just hosts` lists. --keep-going so one run reports every package that fails
build attr:
    nix build '.#{{ attr }}' --keep-going --no-link

# run a VM test named in modules/tests/vm/vm.nix. needs kvm
vm-test name:
    nix build .#checks.x86_64-linux.{{name}} -L --no-link

# rebuild this host with nh (e.g. `just rebuild boot`). servers deploy through colmena
rebuild action="switch" *args:
    nh {{ if os() == "macos" { "darwin" } else { "os" } }} {{ action }} . {{ args }}

# regenerate topology SVGs under images/topology
update-topology:
    out=$(nix build --no-link --print-out-paths .#topology.x86_64-linux.config.output) && \
    mkdir -p images/topology && \
    install -m 644 "$out"/main.svg images/topology/main.svg && \
    install -m 644 "$out"/network.svg images/topology/network.svg && \
    echo "wrote images/topology/main.svg and images/topology/network.svg"

# bump flake inputs and the caddy hash that moves with nixpkgs' go. update-flake.yml runs it weekly
bump:
    nix flake update
    just _caddy-hash

# bump, then commit the lock and the hash together and push
update: bump _commit-bump
    git push

[private]
_commit-bump:
    git diff --quiet -- flake.lock {{ caddy_file }} || git commit -m "chore(flake): update inputs" -- flake.lock {{ caddy_file }}

# refresh lab.caddy.package's vendor hash after a caddy or plugin bump, and commit it
update-caddy-hash:
    just _caddy-hash
    git diff --quiet -- {{ caddy_file }} || git commit -m "chore(caddy): update vendor hash" -- {{ caddy_file }}

# rewrite lab.caddy.package's vendor hash from the mismatch error. an unchanged hash is not an error
[private]
_caddy-hash:
    #!/usr/bin/env bash
    set -euo pipefail
    file={{ caddy_file }}
    old=$(sed -n 's/.*hash = "\(sha256-[^"]*\)".*/\1/p' "$file")
    fake="sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    trap 'sed -i "s#$fake#$old#" "$file"' EXIT
    sed -i "s#$old#$fake#" "$file"
    out=$(nix build .#nixosConfigurations.mesa-edge-01.config.lab.caddy.package --no-link 2>&1) || true
    new=$(grep -oP 'got:\s+\Ksha256-\S+' <<<"$out" | head -1) || true
    if [ -z "$new" ]; then
      echo "$out" >&2
      echo "caddy-hash: build failed without a hash mismatch" >&2
      exit 1
    fi
    trap - EXIT
    sed -i "s#$fake#$new#" "$file"
    if [ "$new" = "$old" ]; then echo "caddy-hash: unchanged"; else echo "caddy-hash: $old -> $new"; fi
