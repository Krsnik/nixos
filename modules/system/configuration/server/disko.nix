{ inputs, self, ... }: {
  flake = {
    # btrfs with subvolumes root (wiped on every boot, impermanent-root), persist, nix and swap.
    # No LUKS: the TrueNAS VMs' disks are zvols on the NAS, the vps' is Gandi's.
    # Swap is a swapfile in its own nocow subvolume.
    nixosModules.server-disko =
      { config, lib, ... }:
      let
        cfg = config.server-disko;
        btrfsOptions = [
          "compress=zstd"
          "noatime"
        ];
        esp = {
          ESP = {
            type = "EF00";
            size = "512M";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
        };
      in
      {
        imports = [
          inputs.disko.nixosModules.default
          self.nixosModules.impermanent-root
        ];

        options.server-disko = {
          device = lib.mkOption {
            type = lib.types.str;
            default = "/dev/vda";
            description = "The disk; /dev/vda on the TrueNAS VMs, /dev/xvda on the vps.";
          };
          boot = lib.mkOption {
            type = lib.types.enum [
              "efi"
              "bios"
            ];
            default = "efi";
            description = "EFI (an ESP) or BIOS (grub with a BIOS boot partition and /boot, the vps).";
          };
          swapSize = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            example = "16G";
            description = "Size of the swapfile in the swap subvolume; null for none.";
          };
        };

        config = {
          disko.devices.disk.main = {
            inherit (cfg) device;
            type = "disk";
            content = {
              type = "gpt";
              partitions =
                (
                  if cfg.boot == "efi" then
                    esp
                  else
                    {
                      bios = {
                        type = "EF02";
                        size = "1M";
                      };
                      # grub's modules and menu: on the wiped root they would be gone at the second boot.
                      boot = {
                        size = "1G";
                        content = {
                          type = "filesystem";
                          format = "ext4";
                          mountpoint = "/boot";
                        };
                      };
                    }
                )
                // {
                  root = {
                    size = "100%";
                    content = {
                      type = "btrfs";
                      extraArgs = [ "-f" ];
                      subvolumes = {
                        "/root" = {
                          mountpoint = "/";
                          mountOptions = btrfsOptions;
                        };
                        "/persist" = {
                          mountpoint = "/persist";
                          mountOptions = btrfsOptions;
                        };
                        "/nix" = {
                          mountpoint = "/nix";
                          mountOptions = btrfsOptions;
                        };
                      }
                      // lib.optionalAttrs (cfg.swapSize != null) {
                        "/swap" = {
                          mountpoint = "/.swapvol";
                          swap.swapfile.size = cfg.swapSize;
                        };
                      };
                    };
                  };
                };
            };
          };

          # The disk is only laid out by a reinstall: refuse to deploy this onto the old ext4 root, which wouldn't boot again.
          system.preSwitchChecks.impermanentLayout = ''
            if [ "$(stat --file-system --format=%T /)" != btrfs ]; then
              echo "this server still has its old disk layout (/ is not btrfs) and wouldn't boot: just install ${config.networking.hostName}" >&2
              exit 1
            fi
          '';

          # Only the key that is kept: the default RSA and ML-DSA ones would be new on every boot.
          services.openssh.hostKeys = [
            {
              path = "/etc/ssh/ssh_host_ed25519_key";
              type = "ed25519";
            }
          ];

          impermanent-root = {
            device = "/dev/disk/by-partlabel/disk-main-root";
            # A short safety net for state nobody declared; the declared state is backed up (backup-source).
            keepOldRootsDays = 7;
            # The ssh host key is the machine's sops identity and pinned everywhere (inventory.sshHostKey): it must exist
            # before the activation decrypts the secrets, so it is bound in the initrd.
            files =
              map
                (file: {
                  inherit file;
                  inInitrd = true;
                  mode = if lib.hasSuffix ".pub" file then "0644" else "0600";
                })
                [
                  "/etc/ssh/ssh_host_ed25519_key"
                  "/etc/ssh/ssh_host_ed25519_key.pub"
                ];
            # The state of DynamicUser services (alloy's positions and WAL, blocky), which systemd wants 0700.
            directories = [
              {
                directory = "/var/lib/private";
                mode = "0700";
              }
            ];
          };
        };
      };
  };
}
