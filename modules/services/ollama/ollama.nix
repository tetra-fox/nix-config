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
      # nixpkgs sqlalchemy 2.1 breaks its opentelemetry-instrumentation-sqlalchemy dep (needs < 2.1)
      # TODO: re-enable once nixpkgs builds open-webui again
      enable = false;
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

    # open-webui defaults to 8080 and ollama listens on 11434. both bind 127.0.0.1, so
    # nothing leaves the box and no firewall port is opened
    assertions = [
      {
        assertion = config.services.open-webui.host == "127.0.0.1" && config.services.ollama.host == "127.0.0.1";
        message = "ollama: the stack assumes ollama and open-webui bind 127.0.0.1. a routable address needs auth (WEBUI_AUTH) and firewall handling before this assertion goes";
      }
    ];
  };
}
