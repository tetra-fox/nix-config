# nvidia

nvidia driver bundle (kernel module + userland + xserver video driver), plus the nixos cuda team's binary cache (`cache.nixos-cuda.org`) as a substituter. an optional prometheus exporter scrapes the GPU and registers with `lab.monitoring`.

```nix
# nixos = config.flake.modules.nixos
imports = [nixos.nvidia];
lab.nvidia.exporter.enable = true;
```

`homeManager.nvidia` sets the session variables that point VA-API, GBM and GLX at the nvidia driver.

the server profile (`nixos.server`) sets `hardware.nvidia.powerManagement.enable`, `nvidiaSettings` and `videoAcceleration` to `false`. a headless host does not suspend, and the settings gui and va-api pull gtk, gstreamer and pipewire.

pascal and older GPUs (GTX 10xx, 9xx) need the legacy 580 driver and have no open kernel module. a host with one overrides both:

```nix
hardware.nvidia = {
  open = false;
  package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
};
```

## options

- `lab.nvidia.exporter.enable` (default `false`) - run nvidia-gpu-exporter and contribute its scrape job, grafana dashboard 14574 and a gpu temperature alert (85C for 15 minutes)

## gotchas

- `services.xserver.videoDrivers = ["nvidia"]` is metadata that pulls in the driver package. it does not enable xserver, so it is safe on headless servers
- `hardware.nvidia.open`, `powerManagement.enable` and `nvidiaSettings` are `mkDefault`, so a host or the server profile overrides them without `mkForce`
