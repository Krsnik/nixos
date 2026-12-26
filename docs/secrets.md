# Secrets

Secrets are managed with sops via [sops-nix](https://github.com/mic92/sops-nix).

## Development Key

Create a _age_ key with:

```sh
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
```

The file contains a private key.
Back it up!

## Who Can Read a File

`.sops.yaml` is generated, don't edit it ([`modules/lib/sopsConfig.nix`](../modules/lib/sopsConfig.nix)).
A file is readable by the admins (`inventory.adminAgeKeys`) and by every machine whose sops secrets come from it:
a host's `sops.secrets`, a microvm's (its sandbox's `secrets.entries`), and the files a machine will read before they exist
(a sandbox's `secrets.path`, a microvm's host key file).
Each machine's identity is `age` in the [inventory](../modules/inventory.nix), the `ssh-to-age` of its ssh host key; `nix flake check` (`sops-config`) checks both, and that `.sops.yaml` is up to date.

After adding a machine or service, or moving a service to another host:

```sh
just secrets-sync   # regenerates .sops.yaml and re-encrypts every file for its readers (needs your admin key)
```

A file nobody uses any more keeps only the admins as readers.

## Creating Missing Secrets

```sh
just generate-secrets [name]
```

creates what the sandboxes declare but their sops files don't have yet: a microvm's ssh host key, its NVMe-oF keys, and every entry with `random = true`.
It never changes an existing value, so it is safe to run at any time.
It lists the other missing entries; those are logins you use or have to match something elsewhere (a mail password, an API key), so you set them with `sops <file>`.
Mark an entry `random` only if nobody but the sandbox's own services uses it, e.g. a database password.

Some secrets come from their own recipe: `new-tailnet-keys`, `new-attic-tokens`, `new-attic-cache-key`, `new-ntfy-users`, `new-syncthing-key`, `new-mail-tls-key`.

## Host Keys of the microvms

Each microvm's ssh host key is in its own file, `secrets/host-keys/<name>.sops.yaml`, readable by you and the host that runs it,
so a microvm moves to another host with its identity (and with it access to its own secrets, NVMe-oF volume and inventory entry).
`just new-microvm-host-key <name> [host]` creates it.

## References

- [NixOS Secrets Management](https://youtu.be/6EMNHDOY-wo) by [EmergentMind](https://www.youtube.com/@Emergent_Mind)
- [NixOS Secrets Management | Sops-Nix](https://youtu.be/G5f6GC7SnhU) by [Vimjoyer](https://www.youtube.com/@vimjoyer)
