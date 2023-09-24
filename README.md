# My Systems Flake

This flake contains the system topology of my main desktops and RaspberryPIs.

## Desktop PC

Build with `sudo nixos-rebuild switch --flake .#pc`

After first deployment it suffices to do `nrs` for `sudo nixos-rebuid switch ...` or `nrb` for `sudo nixos-rebuild boot ...`.

## Laptop

My laptop is a `Thinkpad X1 Carbon Gen7` and thus needs an extra module from `nixos-hardware`.
The rest is similar to my desktop:

Build with `sudo nixos-rebuild switch --flake .#laptop`

After first deployment it suffices to do `nrs` for `sudo nixos-rebuid switch ...` or `nrb` for `sudo nixos-rebuild boot ...`.

### Fingerprint

Use `fprintd-enroll` to register your fingerprint.

## Raspberry PI

Due to the limited hardware of the RaspberryPIs it is recommended to build the configurations on your current system by emulating.
On NixOS systems other than `aarch-64-linux` add this to your configuration:

```nix
{
  boot.binfmt.emulatedSystems = ["aarch64-linux"];
}
```

On other systems you will have to figure this out yourself.

### Homebase

#### homebase-minimal

`homebase-minimal` is just is a minimal working system that has only a ssh connection configured.
An image can be built by doing `nix build .#images.homebase-minimal`.

#### homebase-full

`homebase-full` is a fully configured reverse proxy, add blocker, vpn, uptime checker and dyn-dns for my home system.
An image can be built by doing `nix build .#images.homebase-full`.
This configurations can also be deployed remotely with `deploy .#homebase`.
