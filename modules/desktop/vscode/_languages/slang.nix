{pkgs, ...}: {
  programs.vscodium.profiles.default = {
    extensions = with pkgs.open-vsx; [
      shader-slang.slang-language-extension
    ];
    userSettings = {
      "slang.slangdLocation" = "${pkgs.shader-slang}/bin/slangd";
      "slang.format.clangFormatLocation" = "${pkgs.clang-tools}/bin/clang-format";
      # the default restyles any project without a .clang-format to microsoft braces on save
      "slang.format.clangFormatFallbackStyle" = "none";
      "[slang]" = {
        "editor.defaultFormatter" = "shader-slang.slang-language-extension";
      };
    };
  };
}
