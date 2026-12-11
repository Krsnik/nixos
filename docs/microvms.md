# Micro VMs

## Notes

The Hypervisor backend cannot handle volumes that are exactly `2GiB` in size.
The same goes for memory: `memorySize = 2048` doesn't work, so guests that need more than 1024 take 2560.

## Inventory

Every microvm needs an entry in [`modules/inventory.nix`](../modules/inventory.nix) with its `ip` and `stateVersion`.
Set `stateVersion` to the current release when the microvm is created and never raise it with a release upgrade: its persistent state (e.g. the PostgreSQL major) depends on it.
See [Upgrading](upgrading.md).

## Host Key

Every microvm gets its ssh host key from `services/<name>/ssh_host_ed25519` in `secrets/hosts/hypervisor.sops.yaml`.
The key also decrypts the microvm's own secrets.
Generate it with:

```sh
just new-microvm-host-key <name>
```

It refuses to overwrite an existing key, since that would break every secret encrypted for the old one.
Add the printed age key to `.sops.yaml` for the microvm's sops file.
