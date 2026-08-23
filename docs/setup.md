# Setup

## Installer

This flake ships a general installer which comes with ssh enabled and also ships further installation utilities and this flake (so it does not need to be pulled from the web).

Build it with:

```sh
nix build .#nixos-installer
```

The resulting iso will be at `result/iso/<nixos-installer-name>.iso`.

## Getting Hardware configuration (on new hardware)

Run

```sh
nixos-generate-config --root /tmp/config --no-filesystems
```

and take note of of `/tmp/config/etc/nixos/hardware-configuration.nix`.

## Installation (Workstation)

```sh
cd /etc/nixos
nix develop .#first-install
disko-install --flake .#<system> --disk <disk-name> <disk-device>
sudo disko --mode destroy,format,mount --flake .#<system>
```

Example:

```sh
disko-install .#server --disk main /dev/vda
```

While formatting you will be asked for a password which is used for disk encryption with LUKS.
Make sure you have the correct keyboard layout set.
