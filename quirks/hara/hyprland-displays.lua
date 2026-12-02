-- the panel's edid prefers 60hz. vrr 2 is fullscreen-only, always-on vrr flickers on oled at low fps
hl.monitor({ output = "DP-1", mode = "3840x2160@240", position = "0x0", scale = @main_scale@, vrr = 2, cm = "hdr", bitdepth = 10 })
hl.monitor({ output = "DP-3", mode = "preferred", position = "auto-left", scale = @side_scale@ })
hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto-right", scale = @side_scale@ })

hl.on("hyprland.start", function()
  hl.exec_cmd("@xrdb@ -merge @xresources@")
end)
