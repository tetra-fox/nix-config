# opencode

agentic coding tui, wired to the local ollama stack (`nixos.ollama`).

```nix
# homeManager = config.flake.modules.homeManager
imports = [homeManager.opencode];
```

ollama isn't a built-in opencode provider, so this defines one pointing at the
local server's openai-compatible endpoint (`http://127.0.0.1:11434/v1`). the
default model is `ollama/qwen3.6:27b`. title generation uses `ollama/gemma4:26b`.

## models

opencode only offers models listed in the `provider.ollama.models` map, and each
name must match a model pulled on the host. to add a model, pull it, then add an
entry to the map in `opencode.nix`.

```sh
ollama pull qwen3.6:27b   # 17GB, 27B dense, multimodal
ollama pull gemma4:26b    # 18GB, 26B MoE / 4B active, multimodal
```

## hosted providers

opencode knows anthropic, openai and the other hosted providers natively and
needs no config for them. `opencode auth login` stores a key, and `/models` in
the tui switches model. with no login, the ollama default above applies.

## gotchas

- qwen3.6:27b is dense, so every token runs all 27B parameters and it streams
  slower than an MoE of similar size
- the provider `baseURL` ends in `/v1`, the openai-compatible path
