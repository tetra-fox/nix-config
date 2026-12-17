# sops

sops-nix wiring. every server has it through the server profile, and hara imports it by name. a host decrypts with its own hybrid ML-KEM-768 + X25519 age key, which the `sops-pq-key` unit generates on first boot at `/var/lib/sops-nix/key.txt`, under `/persist` on a host with impermanence.

## usage

```nix
imports = [config.flake.modules.nixos.sops];
```

a module declares its secrets next to their consumer:

```nix
sops.secrets."myapp/api_key" = {};
sops.templates."myapp.env".content = ''
  API_KEY=${config.sops.placeholder."myapp/api_key"}
'';
```

a secret is read from `secrets/shared/<site>/<name>.yaml` or `secrets/shared/<name>.yaml` when that file exists, on every host that declares it. `<name>` is the secret's name with `/` replaced by `-`.

## options

| Option | Default | Description |
|---|---|---|
| `lab.sops.secretsFile` | `secrets/<hostname>.yaml` when it exists, else null | the encrypted yaml this host's secrets are read from by default |

## gotchas

- the first deploy on a fresh host fails to decrypt until the recipient in `recipient.txt`, next to the key, is added to `.sops.yaml` and the files are re-encrypted. services that need secrets fail to start with sops-nix activation errors
