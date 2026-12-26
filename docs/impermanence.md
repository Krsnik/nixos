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

All servers were reinstalled on 2026-12-26. disko can't convert ext4 in place, so deploying this layout to a server with an ext4 root is refused. The new VM is installed next to the old one, which stays as the way back.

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

If homebase is lost, headscale's state is in last night's backup (`TITAN/backups/homebase`, a dump of the database and the server's key, with snapshots; its owner's ID is pinned).
tailscaled then joins as a new node with the shared key; nothing depends on homebase's tailnet address. With the backup VM reachable over the LAN:

```sh
ssh backup sudo tar -C /backups/homebase/headscale -cf - . \
  | ssh root@10.0.0.100 'mkdir -p /mnt/persist/var/lib/headscale && tar -C /mnt/persist/var/lib/headscale --numeric-owner -xpf -'
```

From away, the way in is the forgejo VM, whose ssh port the router forwards: `JUMP=admin@<public ip> just install homebase root@10.0.0.100`.
The LAN has no DNS meanwhile, so build the system beforehand and give the installer another resolver.

### vps

Reinstalled in place on 2026-12-26 (mail was down for 25 minutes): there is no second address with the right PTR, and Gandi can't boot an ISO. Senders retry for days.
Not between 02:50 and 04:30, when the backup runs (dump at 02:50, pull at 03:00 UTC). Use the public address, the tailnet is gone in the installer.

The vps has 944 MiB of RAM, so `just install vps` doesn't work as it is:

- **kexec hangs on Gandi's Xen.** nixos-anywhere's installer runs there when GRUB boots it: unpack its `bzImage` and `initrd` to `/boot`, append to the initrd what the tarball's `run` script does (login and host keys, network),
  add a menu entry to `grub.cfg` with the `init=` and parameters from that script, and choose it for the next boot only (`grub-editenv /boot/grub/grubenv set next_entry=<id>`). The boot after that is the old system again.
- **Only the slim disko script fits** (`--no-disko-deps`, or `diskoScriptNoDeps`): the normal one brings 384 MB of tools into RAM and fails after erasing the disk.
- **Copying the system needs swap**, so disko and the install are separate runs.

Until the disk is erased, a reboot brings the old system back; after that, retry from the installer, or reset the volume to Gandi's NixOS image.

1. Check the last backup, and build the system beforehand.
1. Stop everything that writes, and copy the state to the workstation (it holds private keys: delete it afterwards). `/var/lib/nixos` is part of it, so the owners keep their IDs.

   ```sh
   umask 077
   dirs=$(just persisted vps | awk '$1 ~ "^/var/" && $1 !~ "^/var/(log|lib/systemd|lib/private)$" { print substr($1, 2) }' | tr '\n' ' ')
   ssh admin@<public ip> sudo systemctl stop postfix dovecot rspamd redis-rspamd postsrsd phpfpm-roundcube radicale nginx postgresql tailscaled
   ssh admin@<public ip> "sudo tar -C / --numeric-owner -czpf - $dirs etc/ssh/ssh_host_ed25519_key etc/ssh/ssh_host_ed25519_key.pub" > state.tar.gz
   tar -tzf state.tar.gz | wc -l
   ```

1. Boot the installer (above), then:

   ```sh
   nixos-anywhere --flake path:.#vps --target-host root@<public ip> --build-on local --no-disko-deps --phases disko   # ERASES the disk
   ssh root@<public ip> swapon /mnt/.swapvol/swapfile
   nixos-anywhere --flake path:.#vps --target-host root@<public ip> --build-on local --phases install
   ssh root@<public ip> tar -C /mnt/persist --numeric-owner -xpzf - < state.tar.gz
   ssh root@<public ip> reboot
   ```

1. Check: `systemctl --failed`, the tailnet address is still the inventory's `tailnetIp`, `sudo systemctl start dane-check`, a mail in and out, Roundcube, a calendar.
   Reboot once more and check again: only then is it proven that the state survives.

One host at a time, homebase never together with hypervisor.
