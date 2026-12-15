_: {
  flake.modules.nixos.ollama = {config, ...}: {
    services.ollama = {
      enable = true;
      # package left at the upstream (cpu) default. a gpu host overrides it
      environmentVariables = {
        OLLAMA_KEEP_ALIVE = "30m";
        OLLAMA_CONTEXT_LENGTH = "65536";
      };
      # pulled on rebuild. qwen3.6:27b is the primary coder, gemma4:26b for vision
      loadModels = [
        "qwen3.6:27b"
        "gemma4:26b"
      ];
    };

    services.open-webui = {
      enable = true;
      # the ollama endpoint open-webui talks to
      environment = {
        OLLAMA_API_BASE_URL = "http://127.0.0.1:${toString config.services.ollama.port}";
        # single-user desktop stack, skip the login wall
        WEBUI_AUTH = "False";
        # no outbound telemetry (re-stated because setting environment replaces the module defaults)
        SCARF_NO_ANALYTICS = "True";
        DO_NOT_TRACK = "True";
        ANONYMIZED_TELEMETRY = "False";
      };
    };

    # TODO: remove when nixpkgs#578265 lands. my fucking god please merge this shit
    nixpkgs.overlays = [
      (_: prev: {
        pythonPackagesExtensions =
          prev.pythonPackagesExtensions
          ++ [
            (_: pyPrev: {
              # TODO: remove when nixpkgs unbreaks posthog. its test suite pins mcp<2, runtime doesn't need mcp
              posthog = pyPrev.posthog.overridePythonAttrs (old: {
                doCheck = false;
                meta = old.meta // {broken = false;};
              });
            })
          ];
      })
    ];

    # open-webui defaults to 8080 and ollama listens on 11434. both bind 127.0.0.1, so
    # nothing leaves the box and no firewall port is opened
    assertions = [
      {
        assertion = config.services.open-webui.host == "127.0.0.1" && config.services.ollama.host == "127.0.0.1";
        message = "ollama: the stack assumes it is localhost-only; if you bind either service to a routable address, add auth (WEBUI_AUTH) and firewall handling before removing this assertion";
      }
    ];
  };
}
