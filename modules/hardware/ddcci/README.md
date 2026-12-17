# ddcci

exposes DDC/CI monitor brightness as native linux backlight devices. loads
`ddcci_backlight`, which registers each DDC/CI monitor as
`/sys/class/backlight/ddcci*`, so `brightnessctl` and compositor sliders drive
external monitors like a laptop panel.

on a desktop with no internal panel this is the only way to get a
`/sys/class/backlight` device at all.

```nix
# nixos = config.flake.modules.nixos
imports = [nixos.ddcci];
lab.ddcci.forceProbe = true; # nvidia
```

## options

- `lab.ddcci.forceProbe` (default `false`) - run `ddcci-attach`, which binds
  `ddcci` to each nvidia i2c bus that carries a monitor. it only walks
  `NVIDIA i2c adapter` buses, so it does nothing on intel/amd

## usage

```sh
ls /sys/class/backlight/          # expect ddcci* entries, one per monitor
brightnessctl -d 'ddcci*' set 60%
journalctl -u ddcci-attach        # per-bus bound / skipped / failed lines
```

if nothing shows up, `ddcutil detect` shows whether the monitors answer DDC/CI at
all. no answer means bad cable, DDC/CI disabled in the monitor's OSD, or a bus
the GPU doesn't expose.

## gotchas

- the driver does not auto-probe on kernel 6.8 and later and logs `Auto-probing
  of displays is not available on kernel 6.8 and later`, so no backlight device
  appears without `forceProbe`. the attach runs once at boot and on each drm
  `change` uevent with `HOTPLUG=1`
- the attach binds a bus only when its 128-byte EDID at 0x50 validates (header
  and checksum) twice in a row. a `ddcci 0x37` write to a DP bus with no monitor
  on it is unsafe: on the valve index HMD's port it wedges the headset firmware,
  and the board POST then stalls about 40 seconds on each warm reboot until the
  headset is power-cycled
- a failed probe leaves `N-0037` bound, and a second `new_device` write to the
  same address returns EBUSY, so each attempt deletes the stub first
