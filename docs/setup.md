# Setup

## Installer

This flake ships a general installer which comes with ssh enabled and also ships further installation utilities and this flake (so it does not need to be pulled from the web).

Build it with:

```sh
nix build path:.#nixos-installer
```

The resulting iso will be at `result/iso/<nixos-installer-name>.iso`.

## Getting Hardware configuration (on new hardware)

Run

```sh
nixos-generate-config --root /tmp/config --no-filesystems
```

and take note of `/tmp/config/etc/nixos/hardware-configuration.nix`.

## Inventory entry

Every host needs an entry in [`modules/inventory.nix`](../modules/inventory.nix), keyed by its `networking.hostName`, with at least `stateVersion`: the release it is installed with.
Servers also get their `ip`.
Never raise `stateVersion` with a release upgrade, see [Upgrading](upgrading.md).

## Installation (Workstation)

```sh
cd /etc/nixos
nix develop path:.#first-install
disko-install --flake path:.#<system> --disk <disk-name> <disk-device>
sudo disko --mode destroy,format,mount --flake path:.#<system>
```

Example:

```sh
disko-install --flake path:.#x1 --disk main /dev/nvme0n1
```

While formatting you will be asked for a password which is used for disk encryption with LUKS.
Make sure you have the correct keyboard layout set.

## Installation (Server, remote via nixos-anywhere)

For headless/remote hosts reachable only over SSH (no physical/console access needed), use [nixos-anywhere](https://github.com/nix-community/nixos-anywhere) instead: it kexecs the target into a NixOS installer over the network, then partitions (via the host's disko module, `server-disko` for the servers) and installs directly.
`nixos-anywhere` is available in the default dev shell.

```sh
cd /etc/nixos
nix develop path:.
nixos-anywhere --flake path:.#<system> --target-host root@<ip>
```

Example:

```sh
nixos-anywhere --flake path:.#hypervisor-gpu --target-host root@10.0.0.177
```

The target only needs SSH access as `root` (or a user with passwordless sudo) into any Linux
with `kexec` support - see the
[nixos-anywhere quickstart](https://github.com/nix-community/nixos-anywhere/blob/main/docs/quickstart.md)
for the full prerequisites and options (e.g. `--build-on-remote` for slow local machines,
`--disk-encryption-keys` for LUKS).
