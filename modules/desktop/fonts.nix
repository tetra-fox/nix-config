{
  flake.modules.homeManager.fonts = {pkgs, ...}: {
    # extras only - default serif/sans/mono/emoji are installed by stylix
    home.packages = [
      pkgs.cascadia-code
      pkgs.sf-pro
    ];
  };
}
