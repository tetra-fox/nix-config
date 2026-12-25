{
  flake.modules.homeManager.opencode = _: {
    programs.opencode = {
      enable = true;

      settings = {
        model = "ollama/qwen3.6:27b";
        # title/summary generation, the lighter model is enough
        small_model = "ollama/gemma4:26b";

        provider.ollama = {
          npm = "@ai-sdk/openai-compatible";
          name = "Ollama (local)";
          options.baseURL = "http://127.0.0.1:11434/v1";
        };
      };
    };
  };
}
