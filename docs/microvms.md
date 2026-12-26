# Micro VMs

## Notes

The Hypervisor backend cannot handle volumes that are exactly `2GiB` in size.
The same goes for memory: `memorySize = 2048` doesn't work, so guests that need more than 1024 take 2560.

## Inventory

Every microvm needs an entry in [`modules/inventory.nix`](../modules/inventory.nix) with its `ip` and `stateVersion`.
Set `stateVersion` to the current release when the microvm is created and never raise it with a release upgrade: its persistent state (e.g. the PostgreSQL major) depends on it.
See [Upgrading](upgrading.md).

## Host Key

Every microvm gets its ssh host key from `secrets/host-keys/<name>.sops.yaml`, readable by you and the host that runs it ([Secrets](secrets.md)).
The key also decrypts the microvm's own secrets.
Generate it with:

```sh
just new-microvm-host-key <name> [host]
```

(or with all its other missing secrets, once the sandbox is declared: `just generate-secrets <name>`, see [Secrets](secrets.md#creating-missing-secrets).)

It refuses to overwrite an existing key, since that would break every secret encrypted for the old one.
Put the printed public key and age key into the microvm's inventory entry (`sshHostKey`, `age`), then run `just secrets-sync`:
its sops file (`secrets/services/<name>.sops.yaml`) can be created once the sandbox is declared.

## Defining a Service

Every service is declared once, like a container, as the module of the host that runs it (`self.lib.sandbox`, [`sandbox.nix`](../modules/system/modules/sandbox.nix)). It runs in its own microvm, or with `runtime = "host"` on the host itself (the GPU services on hypervisor-gpu):

```nix
nixosModules.forgejo = self.lib.sandbox "forgejo" ({ guest, ... }: {
  vm.memorySize = 1024;                                   # microvm-services.<name>
  expose.git = { port = 3000; public = true; };           # vhost git.krsnik.at, port open to homebase only
  forwarded.ssh = { name = "@"; port = 22; };             # router port forward: public A record (dynamic)
  persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:…";  # the VM's NVMe-oF identity, for all its zvols
  persist.volume = {                                      # NVMe-oF zvol on the NAS: the state
    uuid = "…";
    mountPoint = guest.services.forgejo.stateDir;
    services = [ "forgejo" ];
    postgresql = true;                                    # /var/lib/postgresql bound from the volume
  };
  secrets.entries."mailer/password" = { };               # sops.secrets.<name>, from the service's sops file
  nixos = { sandbox, ... }: {                             # the service itself
    services.forgejo.settings.server.HTTP_PORT = sandbox.expose.git.port;
  };
  host = { };                                             # config for the host that runs it
});
```

| Docker | Sandbox |
| --- | --- |
| image | `nixos`, the machine's NixOS config |
| volumes | `persist.volume` (its own zvol), `shared-volumes.mounts` in `nixos` (NFS) |
| secrets | `secrets.entries` from `secrets/services/<name>.sops.yaml`, decrypted with the microvm's host key (runtime host: the host's sops file) |
| ports | `expose` (through homebase's reverse proxy) |
| published ports | `forwarded` (forwarded by the router, with a public DNS record) |
| network | the inventory's ip and mac; `vpnGateway` sends its internet traffic through a VPN gateway |

- The declaration may read the machine's evaluated config through `guest` (paths, ports the NixOS module defines), and `nixos` and `host` read the declaration as the `sandbox` argument. Each value has one source; `enable`, `runtime`, `vpnGateway`, `nixos` and `host` must never depend on `guest`.
- `host` is for what must be set outside the microvm: an unfree package name (the microvms are built with the host's nixpkgs, cleanuparr), or what the host's other config needs (syncthing's mesh device).
- Directories on the volume: `persist.volume.directories.<path>` with an owner (created on every mount) and/or `bindTo` another path.
- Metrics a machine serves on an exposed port (`monitoring.scrape` on the same port) are hidden by the vhost while a monitoring server runs.
- Shared providers run only when used: the VPN gateway while a sandbox names it, the backup VM while some machine declares `backup-source` paths.

## Snapshots

Every sandbox's state is its zvol, and the backup is a TrueNAS snapshot task on it.
`just sandbox-volumes` lists the zvols; each one marked `yes` needs a snapshot task.

## Caches

`persist.cache` keeps a directory over restarts that is no state, e.g. podman's images: a volume image on the host's disk for a microvm (`/var/lib/microvms/<name>/volumes/cache.img`), a persisted directory with `runtime = "host"`.
Nothing to set up, and no backup: on another host it starts empty.
If one breaks, or its `size` changes, stop the microvm, delete `cache.img` and start it again.

A container whose image comes from `self.lib.dockerImage` then loads it only once per version ([`podman-load-once.nix`](../modules/system/configuration/podman-load-once.nix)).
