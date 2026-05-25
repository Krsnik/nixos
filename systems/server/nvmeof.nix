# NVMe-oF configuration for persistent service state
#
# ARCHITECTURE:
# - Ephemeral root filesystem for reproducibility
# - NVMe-oF targets for persistent service state (anki-sync-server, jellyfin, etc.)
# - NFS mounts for read-mostly media content
#
# SETUP REQUIRED ON TRUENAS:
# 1. Create per-service zvols:
#    - tank/vmstate/anki-sync-server (recommended: 20-50GB)
#    - tank/vmstate/jellyfin (recommended: 100GB+)
#    - etc.
#
# 2. Create NVMe-oF subsystems with targets:
#    - Subsystem: anki-sync-server → Namespace: anki-sync-server
#    - Subsystem: jellyfin → Namespace: jellyfin
#    - etc.
#
# 3. Enable NVMe-oF TCP portal on default port 4420
#
# FIRST TIME SETUP:
# After deploying this config, the NVMe-oF targets will be discovered and
# connected but the underlying devices need to be formatted:
#
#   # List connected devices
#   nvme list
#   nvme list-subsys
#
#   # Format each device (ONE TIME ONLY - data loss!)
#   mkfs.ext4 /dev/nvme0n1
#   mkfs.ext4 /dev/nvme1n1
#   # etc.
#
# MIGRATION FROM NFS:
# To migrate existing data from NFS to NVMe-oF:
#   1. Format the new NVMe device
#   2. Mount it temporarily
#   3. Copy data with: rsync -av source/ /state/service-name/
#   4. Verify data integrity
#   5. Update service to use new mount
#   6. Redeploy and restart service

{ lib, pkgs, ... }:

let
  mkNVMeOF = import ../../lib/mkNVMeOF.nix { inherit lib pkgs; };

  # Configure your NVMe-oF targets here
  # Ensure these targets are created on TrueNAS first:
  #   tank/vmstate/anki-sync-server
  #   tank/vmstate/jellyfin
  #   etc.
  # nvmeofConfig = mkNVMeOF.mkTargets {
  #   address = "10.0.0.101"; # TrueNAS host IP
  #   port = 4420; # NVMe-oF TCP port (default)
  #   targets = [
  #     {
  #       name = "anki-sync-server";
  #       nqn = "nqn.2016-06.org.truenas:anki-sync-server";
  #     }
  #   ];
  #   mountPathPrefix = "/state";
  # };

in
mkNVMeOF.mkNVMeOFService {
  address = "10.0.0.101";
  port = 4420;
  targets = [
    {
      name = "anki-sync-server";
      nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:anki-sync-server";
    }
    {
      name = "jellyfin";
      nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:jellyfin";
    }
  ];
}
