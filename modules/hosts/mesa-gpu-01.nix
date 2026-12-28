{
  config,
  fleet,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  easy-hosts.hosts.mesa-gpu-01.modules = [
    ({
      config,
      lib,
      pkgs,
      ...
    }: let
      whisperPort = 10300;
      # abliterated (refusals removed). textModel is the copy without the vision projector
      baseModel = "lukey03/qwen3.5-9b-abliterated";
      textModel = "qwen3.5-abliterated-9b-text";
    in {
      imports = with nixos; [
        server

        nvidia
      ];

      services.ollama = {
        enable = true;
        package = pkgs.ollama-cuda;
        # HAOS comes in east-west and the trusted vlan over the server vlan, and ollama binds one address.
        # its api has no auth, so the firewall rule below is the only gate
        host = "0.0.0.0";
        environmentVariables = {
          # keep the model in vram so voice commands don't wait on a reload
          OLLAMA_KEEP_ALIVE = "-1";
          # matches home assistant's context window. a request with a different size reloads the model
          OLLAMA_CONTEXT_LENGTH = "16384";
        };
      };

      # cuda builds for every package that has them, matching what the cuda cache builds
      nixpkgs.config.cudaSupport = true;

      # opencv's cuda build can't find the libcuda stub at this nixpkgs pin, which breaks
      # faster-whisper through onnxruntime and openvino. same flag as the upstream fix
      # https://github.com/NixOS/nixpkgs/pull/607053
      # TODO: remove once flake.lock's nixpkgs includes 0e302ec8f3 (in nixos-unstable since 2026-12-26)
      nixpkgs.overlays = [
        (final: prev: {
          opencv4 = prev.opencv4.overrideAttrs (old: {
            cmakeFlags =
              old.cmakeFlags
              ++ [(lib.cmakeOptionType "filepath" "CUDA_CUDA_LIBRARY" "${final.cudaPackages.cuda_cudart}/lib/stubs/libcuda.so")];
          });
          # onnxruntime 1.32's fp4 kernels don't assemble for sm_107, which is in nixpkgs' default
          # arch list for cuda 13.5. no upstream fix yet. whisper only runs its vad through onnxruntime,
          # pinned to the cpu provider, so the cuda provider is not needed here
          # TODO: remove once onnxruntime builds with cudaSupport again (cache.nixos-cuda.org has it)
          onnxruntime = prev.onnxruntime.override {cudaSupport = false;};
        })
      ];

      services.wyoming.faster-whisper.servers.ha = {
        enable = true;
        uri = "tcp://${config.lab.site.internalIp}:${toString whisperPort}";
        device = "cuda";
        language = "en";
        sttLibrary = "faster-whisper";
        # qwen leaves ~1.5GB of vram, small-int8 fits in that
        model = "small-int8";
        # home assistant is pointed at the address directly
        zeroconf.enable = false;
      };

      # nixpkgs puts HF_HOME in /tmp, which DynamicUser makes private per start, so every start refetches
      # the tokenizer and fails without internet. the state dir keeps it across starts
      systemd.services.wyoming-faster-whisper-ha = {
        environment.HF_HOME = lib.mkForce "/var/lib/wyoming/faster-whisper/huggingface";
        # the first start still needs the hub
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = 10;
        };
      };

      # the vision projector widens llama.cpp's fit target by its size plus 1GiB, which pushes layers
      # onto the cpu next to whisper. assist never sends images, so it uses a copy without it
      systemd.services.ollama-text-model = {
        description = "create ${textModel} from ${baseModel} without its vision projector";
        wantedBy = ["multi-user.target"];
        after = ["ollama.service"];
        bindsTo = ["ollama.service"];
        path = [pkgs.curl pkgs.jq];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          DynamicUser = true;
        };
        script = ''
          api=http://127.0.0.1:${toString config.services.ollama.port}/api
          # ollama.service is Type=exec, so it counts as started before the api listens
          until curl -sf "$api/version" >/dev/null; do sleep 1; done
          # pulled here, not via loadModels: the loader is Type=exec and returns before the pull ends.
          # only when missing, a pull contacts the registry even for a present model and fails offline.
          # assist needs a model with tool calling
          show=$(curl -sf "$api/show" -d '{"model": "${baseModel}"}') || {
            curl -sf "$api/pull" -d '{"model": "${baseModel}", "stream": false}' >/dev/null
            show=$(curl -sf "$api/show" -d '{"model": "${baseModel}"}')
          }
          modelfile=$(jq -r .modelfile <<<"$show")
          # ollama lists the weights first and the projector second
          weights=$(sed -n 's#^FROM .*/blobs/sha256-\([0-9a-f]*\)$#\1#p' <<<"$modelfile" | head -n 1)
          renderer=$(sed -n 's/^RENDERER //p' <<<"$modelfile")
          parser=$(sed -n 's/^PARSER //p' <<<"$modelfile")
          jq -n \
            --arg weights "sha256:$weights" --arg renderer "$renderer" --arg parser "$parser" \
            --argjson show "$show" \
            '{
              model: "${textModel}",
              files: {"model.gguf": $weights},
              template: $show.template,
              renderer: $renderer,
              parser: $parser,
              # one "key value" per line, stop repeats and must be a list. fromjson unquotes strings
              parameters: ($show.parameters | split("\n") | map(select(length > 0) | capture("^(?<k>\\S+)\\s+(?<v>.+)$") | .v |= (fromjson? // .))
                | group_by(.k) | map({(.[0].k): (if .[0].k == "stop" then map(.v) else .[0].v end)}) | add
                # the shipped values are the qwen thinking-mode preset, home assistant runs it with thinking off
                # https://unsloth.ai/docs/models/qwen3.5
                | . + {temperature: 0.7, top_p: 0.8}),
              stream: false
            }' | curl -sf "$api/create" -d @-
        '';
      };

      networking.firewall.extraInputRules = lib.concatLines [
        (fleet.allow-from [config.lab.appliances.haosIp] [config.services.ollama.port whisperPort])
        (fleet.allow-from [config.lab.net.trustedCidr] [config.services.ollama.port])
      ];

      lab = {
        site = {
          hostOctet = 180;
        };

        nvidia.exporter.enable = true;
      };

      system.stateVersion = "26.11";
    })
  ];
}
