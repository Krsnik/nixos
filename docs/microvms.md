# Micro VMs

## Notes

The Hypervisor backend cannot handle volumes that are exactly `2GiB` in size.

## Host Key

Every microvm gets its ssh host key from `services/<name>/ssh_host_ed25519` in `secrets/hypervisor.sops.yaml`.
The key also decrypts the microvm's own secrets.
Generate it with:

```sh
just new-microvm-host-key <name>
```

It refuses to overwrite an existing key, since that would break every secret encrypted for the old one.
Add the printed age key to `.sops.yaml` for the microvm's sops file.
