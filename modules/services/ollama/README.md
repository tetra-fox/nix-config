# ollama

local llm stack: ollama (inference) + open-webui (chat frontend), both bound to loopback.

```nix
# nixos = config.flake.modules.nixos
{pkgs, ...}: {
  imports = [nixos.ollama];
  services.ollama.package = pkgs.ollama-cuda; # gpu inference. the default package is cpu-only
}
```

built for the rtx 3090 on hara.

- ollama listens on `127.0.0.1:11434` (openai-compatible API at `/v1`)
- open-webui listens on `127.0.0.1:8080`, points at ollama's API

nothing binds a routable address and no firewall port is opened, so the stack stays on the box. an assertion fails when either service's `host` is anything other than `127.0.0.1`.

open the chat UI at <http://localhost:8080>. `WEBUI_AUTH = "False"` skips the login wall (single-user desktop).

## models

the two models are in `services.ollama.loadModels`, so a rebuild fetches them.

```
qwen3.6:27b   # 17GB, 27B dense, best dense open coder + multimodal. primary
gemma4:26b    # 18GB, 26B MoE / 4B active, multimodal. kept for vision/image work
```

to add another, `ollama pull <name>` by hand or add it to the `loadModels` list.

## gotchas

- setting `services.open-webui.environment` replaces the module's default env, which holds the three no-telemetry vars. the module re-states them so analytics stay off
- 24GB vram fits either q4 model above (17 and 18GB) with headroom for context. gemma4 is MoE, and ollama loads all of its weights into vram even though only 4B params are active per token. q8 (32GB) and fp16 (61GB) quants spill to system RAM and slow down hard
