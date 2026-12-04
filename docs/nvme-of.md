# NVMe over Fabrics

## Module

NVMe-oF connections are handled via the `nvme-of` NixOS module.
The module creates a Systemd connection service for each target and a general prune service.
If a dependency of the service has changed then the connection will be re-established or removed if the config entries were removed completely.
Additional dependencies can be defined like so:

```nix
nvme-of = {
  enable = true;
  targets = {
    "<connection-name>" = {
      address = ...;
      nqn = ...;
      hostNqn = ...;
      dhchapSecretFile = config.sops.secrets."...".path;
      dhchapCtrlSecretFile = config.sops.secrets."...".path;
      restartTriggers = [
        config.sops.secrets."...".sopsFileHash
        config.sops.secrets."...".sopsFileHash
      ];
    };
  };
};
```

## Ordering

The mount that consumes the NVMe-backed block device should depend on the target connection service, not on `remote-fs.target`.

The usual chain is:

1. `network-online.target`
1. `${nvme-of.targets.<connection-name>.serviceName}.service`
1. filesystem mount
1. application service

`remote-fs.target` is still useful as the aggregate target that pulls mount units into boot, but the mount should declare the connection dependency explicitly with `x-systemd.requires` and `x-systemd.after`.

## Connect

```sh
nvme connect \
    --transport=tcp \
    --nqn=$nqn \
    --traddr=$address \
    --trsvcid=$port
```

## Configure

1. List NVMe devices

   ```sh
   $ lsblk
   nvme3n1     259:13   0   100G  0 disk
   ```

1. Create a filesystem

   ```sh
   $ sudo mkfs.ext4 /dev/nvme3n1
   mke2fs 1.47.2 (1-Jan-2025)
   Discarding device blocks: done
   Creating filesystem with 26214400 4k blocks and 6566400 inodes
   Filesystem UUID: 33c8c271-b3b7-4248-bce0-efa85454a5d8
   Superblock backups stored on blocks:
   32768, 98304, 163840, 229376, 294912, 819200, 884736, 1605632, 2654208,
   4096000, 7962624, 11239424, 20480000, 23887872

   Allocating group tables: done
   Writing inode tables: done
   Creating journal (131072 blocks): done
   Writing superblocks and filesystem accounting information: done
   ```

1. Get UUID of the newly created partition

   ```sh
   $ lsblk -f /dev/nvme3n1
   kristian@truenas:~$ lsblk -f /dev/nvme3n1
   NAME    FSTYPE FSVER LABEL UUID                                 FSAVAIL FSUSE% MOUNTPOINTS
   nvme3n1 ext4   1.0         33c8c271-b3b7-4248-bce0-efa85454a5d8
   ```

## Disconnect

```sh
sudo nvme disconnect --nqn $nqn
```

## Topology

`modules/topology.nix` draws every enabled target of every host and microvm as a link on the "NVMe-oF Storage" network.
The link runs from the node whose inventory IP matches the target's `address` (the NAS) to the consumer's virtual `nvme-of` interface, labelled with the mount points.
Nothing has to be declared per target; regenerate with `just generate-topology`.

## Authentication via DHCHAP handshake

`just new-nvme-of-key` prints a host NQN and both DHCHAP keys.
Or by hand:

1. Generate a host NQN

   ```sh
   $ nvme gen-hostnqn
   nqn.2014-08.org.nvmexpress:uuid:77d99c75-0925-4edf-874e-b7d208a3f16b
   ```

1. Add that NQN in the nixos config and NVMe-oF server.

1. Generate a DHCHAP key:

   ```sh
   nvme gen-dhchap-key --nqn="YOUR_HOST_NQN"
   ```

1. Add the key in the NVMe-oF server config.

## References

- [Arch Wiki](https://wiki.archlinux.org/title/NVMe_over_Fabrics)
