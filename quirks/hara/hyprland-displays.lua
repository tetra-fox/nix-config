-- the panel's edid prefers 60hz. vrr 2 is fullscreen-only, always-on vrr flickers on oled at low fps
-- hdr maps sdr white to 80 nits by default, 300 matches kde
hl.monitor({ output = "DP-1", mode = "3840x2160@240", position = "0x0", scale = @main_scale@, vrr = 2, cm = "hdr", bitdepth = 10, sdr_max_luminance = 300 })
hl.monitor({ output = "DP-3", mode = "preferred", position = "auto-left", scale = @side_scale@ })
hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto-right", scale = @side_scale@ })

hl.on("hyprland.start", function()
  hl.exec_cmd("@xrdb@ -merge @xresources@")
end)
