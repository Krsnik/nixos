# NVMe over Fabrics

## 1 Scope

This document describes the `nvme-of` NixOS module and the manual handling of NVMe over Fabrics (NVMe-oF) devices.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

### 3.1

**NQN**

NVMe Qualified Name

name that identifies an NVMe host or subsystem

### 3.2

**DHCHAP**

Diffie-Hellman Hash-based Challenge-Handshake Authentication Protocol

protocol with which an NVMe-oF host and controller authenticate each other

## 4 Module

The `nvme-of` NixOS module creates one systemd connection service per target and one prune service.
When a dependency of a connection service changes, the connection is re-established.
When the configuration entry of a target is removed, the connection is removed.

Additional dependencies are declared with `restartTriggers`:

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

## 5 Ordering

The mount that consumes an NVMe-backed block device shall depend on the connection service of its target, not on `remote-fs.target`.
The dependency shall be declared with `x-systemd.requires` and `x-systemd.after`.

The resulting order is:

1. `network-online.target`
1. `${nvme-of.targets.<connection-name>.serviceName}.service`
1. filesystem mount
1. application service

NOTE `remote-fs.target` still pulls mount units into boot as an aggregate target.

## 6 Manual operation

### 6.1 Connect

```sh
nvme connect \
    --transport=tcp \
    --nqn=$nqn \
    --traddr=$address \
    --trsvcid=$port
```

### 6.2 Create a filesystem

1. List the NVMe devices:

   ```sh
   $ lsblk
   nvme3n1     259:13   0   100G  0 disk
   ```

1. Create a filesystem:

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

1. Read the UUID of the new filesystem:

   ```sh
   $ lsblk -f /dev/nvme3n1
   NAME    FSTYPE FSVER LABEL UUID                                 FSAVAIL FSUSE% MOUNTPOINTS
   nvme3n1 ext4   1.0         33c8c271-b3b7-4248-bce0-efa85454a5d8
   ```

### 6.3 Disconnect

```sh
sudo nvme disconnect --nqn $nqn
```

## 7 DHCHAP authentication

1. Generate a host NQN:

   ```sh
   $ nvme gen-hostnqn
   nqn.2014-08.org.nvmexpress:uuid:77d99c75-0925-4edf-874e-b7d208a3f16b
   ```

1. Add the host NQN to the NixOS configuration and to the NVMe-oF server.

1. Generate a DHCHAP key:

   ```sh
   nvme gen-dhchap-key --nqn="<host NQN>"
   ```

1. Add the key to the NVMe-oF server configuration.

## Bibliography

[1] [NVMe over Fabrics](https://wiki.archlinux.org/title/NVMe_over_Fabrics), ArchWiki
