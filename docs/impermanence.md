# Impermanence

The root filesystem starts empty on every boot; only declared state survives, on the `persist` btrfs subvolume
([preservation](https://github.com/nix-community/preservation)).
The workstations have it on their LUKS volume (`nixosModules.impermanence`); the servers on their plain disk (`nixosModules.server-disko`). Both use [`impermanent-root`](../modules/system/modules/impermanent-root.nix).

## What Survives

- Always: `/etc/machine-id`, `/var/log`, `/var/lib/nixos` (uid/gid allocations), `/var/lib/systemd`.
- Servers: the ssh host key (the sops identity, pinned in the inventory; bound in the initrd so the secrets decrypt) and `/var/lib/private` (DynamicUser services).
- Whatever the modules declare in `impermanent-root.directories`, next to the service they belong to and with its owner and mode, e.g. the mailserver's mail, queue and SRS secret, homebase's headscale database, the hypervisor's `/var/lib/microvms`.
  A plain path is created as `root:root 0755`, and tmpfiles applies that to an existing directory too, so give the owner of anything a service owns.
- Every path the machine backs up (`backup-source.paths`) must be among them: the build fails otherwise.

The previous roots stay under `old_roots/` on the btrfs filesystem for some days after they were replaced (servers 7, workstations 30), to recover state nobody declared:

```sh
sudo mkdir -p /mnt
sudo mount -o subvolid=5 /dev/disk/by-partlabel/disk-main-root /mnt
ls /mnt/old_roots/
```

The microvms are impermanent on their own: their root is wiped on every restart and their state is on NVMe-oF (`persist.volume`).

## Reinstalling a Server

disko can't convert ext4 in place, so a server that still has its old ext4 root has to be reinstalled; until then, deploying to it is refused. The new VM is installed next to the old one, which stays as the way back.

**Never run both at once**: they have the same address, ssh host key and NVMe-oF volumes, and an ext4 volume mounted twice gets corrupted.

1. Once, while the old server runs: `just save-host-key <host>` and `just secrets-sync`.
1. Compare what it keeps (`just remote <host> ls /var/lib /var/lib/private`) with what would survive (`just persisted <host>`).
   The users that own state on an NVMe-oF volume need fixed IDs (`inventory.ids`): a new system allocates its own.
1. Create the new VM on TrueNAS, boot the [installer](setup.md#installer) and run `just install <host> root@<installer-ip>`. It installs but doesn't reboot.
1. Shut both VMs down and turn off the old one's autostart. Give the new VM the old one's MAC address (the router's lease is bound to it) and, on hypervisor-gpu, the GPU. Start it.
1. To go back: shut the new VM down, then start the old one.

`just install <host>` without a target reinstalls the running server in place. That erases `/persist` too.

### homebase

Its own state has to be put back: headscale's database (with the pre-auth keys, so without it no machine can rejoin), tailscaled's node key,
and `/var/lib/nixos`, so the files' owners keep their IDs. `just install` leaves the new system mounted at `/mnt`;
the state goes to `/mnt/persist` before the first boot.

From away, the way in is the forgejo VM, whose ssh port the router forwards: `JUMP=admin@<public ip> just install homebase root@10.0.0.100`.
The LAN has no DNS meanwhile, so build the system beforehand and give the installer another resolver.

One host at a time, homebase never together with hypervisor.
