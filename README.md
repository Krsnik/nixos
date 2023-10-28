# My Systems Flake

This flake contains the system topology of my main desktops and RaspberryPIs.

Every time `nix shell` is invoked can be left out if you just do a `nix develop` before or use `direnv`.

## Imperative configuration steps

To enable [Flathub](https://flathub.org/) do:

```txt
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
```

Then download the following applications:

```txt
flatpak install com.github.tchx84.Flatseal de.shorsh.discord-screenaudio
```

To fix an issue with `discord-screenaudio` not properly displaying on wayland disable `Wayland windowing system` via `flatseal`.

## Desktop PC

Available configurations are:

* `pc`
* `laptop`

Build with

```txt
sudo nixos-rebuild switch --flake .#[configuration]
```

After first deployment it suffices to do `nrs` for `sudo nixos-rebuid switch ...` or `nrb` for `sudo nixos-rebuild boot ...`.
This relies on the flake being saved to `/etc/nixos`.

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

To build an image run:

### Homebase

Available images are:

* `homebase-minimal`  
  A minimal working system that has only a ssh connection configured.
* `homebase-full`  
   A fully configured reverse proxy, add blocker, vpn, uptime checker and dyn-dns for my home system.

An image can be built by doing:

```txt
nix build .#images.[image-name]
```

This `homebase-full` configurations can also be deployed remotely with:

```txt
nix shell nixpkgs#deploy-rs
deploy .#homebase
```

### Flashing

After building the image uncompress it with:

```txt
nix shell nixpkgs#zstd -c unzstd -o nixos-raspberrypi.img ./result/sd-image/*.img.zst
```

Then flash the resulting image onto a device with:

```txt
sudo dd if=nixos-raspberrypi.img of=/path/to/device status=progress
```

After flashing resize the `NIXOS_SD` partition to use the whole size of the disk with a tool like `gnome disks`.

### Cleanup

Delete `nixos-raspberrypi.img` with:

```txt
rm nixos-raspberrypi.img
```

The resulting image will be saved in the nix store and symlinked to the `result` directory.
Therefore to cleanup the file unlink the directory with:

```txt
unlink result
```

After that run:

```txt
nix store gc
```

to remove the image and its dependencies from the nix store.

### Wireguard

Create the keys with:

```txt
nix shell nixpkgs#wireguard-tools
umask 077
mkdir ~/keys
wg genkey > ~/keys/wireguard
wg pubkey < ~/keys/wireguard > ~/keys/wireguard.pub
```

## References

This repo has be inspired by and used code from:

* [Matthew Croughan's Example](https://github.com/MatthewCroughan/raspberrypi-nixos-example)
* [NixOS: On Raspberry Pi 3B](https://myme.no/posts/2022-12-01-nixos-on-raspberrypi.html)
