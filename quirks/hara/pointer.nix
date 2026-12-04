{...}: let
  scales = import ./display-scales.nix;
  # a flat profile multiplies deltas by 1 + speed, and they land in logical px. 1/scale puts
  # one mouse count on one physical pixel of the main display
  speed = 1 / scales.main - 1;
in {
  wayland.windowManager.hyprland.extraLuaFiles.pointer.content = builtins.toFile "pointer.lua" ''
    hl.config({ input = { sensitivity = ${builtins.toJSON speed} } })
  '';

  programs.plasma.input.mice = [
    {
      name = "Logitech G502";
      vendorId = "046d";
      productId = "407f";
      acceleration = speed;
      accelerationProfile = "none";
    }
  ];
}
