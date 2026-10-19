# Setup

## 1 Scope

This document describes how NixOS is installed on a new workstation or server from this flake.

## 2 Normative references

The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document.

- [Git SHA-256](sha-256.md)

## 3 Terms and definitions

### 3.1

**system**

attribute name of a NixOS configuration in this flake

EXAMPLE `hypervisor`, `hypervisor-gpu`.

## 4 Installer

The flake provides an installer image with SSH enabled, further installation utilities and a copy of this flake, so that the flake does not need to be fetched from the network.

Build it:

```sh
nix build path:.#nixos-installer
```

The image is written to `result/iso/<nixos-installer-name>.iso`.

## 5 Hardware configuration

On new hardware, generate a hardware configuration:

```sh
nixos-generate-config --root /tmp/config --no-filesystems
```

The relevant output is `/tmp/config/etc/nixos/hardware-configuration.nix`.

## 6 Installation on a workstation

```sh
cd /etc/nixos
nix develop path:.#first-install
disko-install --flake path:.#<system> --disk <disk-name> <disk-device>
sudo disko --mode destroy,format,mount --flake path:.#<system>
```

EXAMPLE

```sh
disko-install --flake path:.#hypervisor --disk main /dev/vda
```

During formatting, a password for LUKS disk encryption is requested.
The correct keyboard layout shall be set before the password is entered.

## 7 Installation on a server

Headless hosts that are reachable only over SSH are installed with nixos-anywhere [1].
It boots the target into a NixOS installer through kexec, partitions it with the `disko.nix` of the host and installs the system.
`nixos-anywhere` is available in the default development shell.

```sh
cd /etc/nixos
nix develop path:.
nixos-anywhere --flake path:.#<system> --target-host root@<ip>
```

EXAMPLE

```sh
nixos-anywhere --flake path:.#hypervisor-gpu --target-host root@10.0.0.177
```

The target shall run Linux with `kexec` support and shall accept SSH logins as `root` or as a user with passwordless sudo.

NOTE `--build-on-remote` builds on the target, which helps with slow local machines. `--disk-encryption-keys` provides LUKS keys. See [2] for all prerequisites and options.

## Bibliography

[1] [nixos-anywhere](https://github.com/nix-community/nixos-anywhere)

[2] [nixos-anywhere quickstart](https://github.com/nix-community/nixos-anywhere/blob/main/docs/quickstart.md)
