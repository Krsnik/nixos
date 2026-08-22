# NVMe over Fabrics

## Connect

```sh
sudo nvme connect \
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
