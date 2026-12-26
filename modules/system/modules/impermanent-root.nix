{ inputs, ... }: {
  flake = {
    # A btrfs root that starts empty on every boot: only what is declared survives, on the `persist` subvolume (preservation).
    # Shared by the workstations (nixosModules.impermanence) and the servers. The layout it needs: btrfs subvolumes `root`
    # (mounted at /), `persist` (/persist) and `nix` (/nix) on `device` (lib.diskSetup, nixosModules.server-disko).
    #
    # What survives:
    # - /var/lib/nixos: the uid/gid allocations; without it a user added before an existing one shifts the numbers, and
    #   the files on /persist belong to the wrong user;
    # - /var/lib/systemd: when Persistent= timers last ran (else they catch up on every boot), the random seed;
    # - /etc/machine-id: else every boot is a new machine to the journal and DHCPv6;
    # - /var/log: the journal of the boots before a crash, which Alloy may not have shipped to Loki yet (user, 2026-12-20);
    # - `directories` and `files`, declared by the module that owns the state, with its owner and mode (plain paths are
    #   created as root:root 0755, and tmpfiles applies that to existing directories too).
    # Whatever the machine backs up (backup-source.paths) must be among them: worth a backup means worth keeping (asserted).
    # The old roots stay for `keepOldRootsDays` under old_roots/ (cheap on btrfs: only what changed), to recover what wasn't declared.
    nixosModules.impermanent-root =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.impermanent-root;
      in
      {
        key = "impermanent-root";

        imports = [ inputs.preservation.nixosModules.default ];

        options.impermanent-root = {
          device = lib.mkOption {
            type = lib.types.str;
            example = "/dev/mapper/crypted";
            description = "The btrfs filesystem holding the `root`, `persist` and `nix` subvolumes.";
          };

          keepOldRootsDays = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 30;
            description = "How long the previous roots stay under old_roots/ on the btrfs filesystem.";
          };

          directories = lib.mkOption {
            type = with lib.types; listOf (either str attrs);
            default = [ ];
            example = [
              "/var/lib/acme"
              {
                directory = "/var/lib/headscale";
                user = "headscale";
              }
            ];
            description = "Directories that survive, as preservation takes them (a path, or an attrset with its owner and mode).";
          };

          files = lib.mkOption {
            type = with lib.types; listOf (either str attrs);
            default = [ ];
            description = "Files that survive, as preservation takes them.";
          };
        };

        config = {
          assertions =
            let
              preserved = map (entry: entry.directory or entry) cfg.directories;
              kept = path: lib.any (dir: path == dir || lib.hasPrefix "${dir}/" path) preserved;
            in
            lib.mapAttrsToList (name: path: {
              assertion = kept path;
              message = "impermanent-root: backup-source.paths.${name} (${path}) is backed up but wiped on every boot; declare it in impermanent-root.directories.";
            }) (config.backup-source.paths or { });

          # darling erasure
          boot.initrd.systemd = {
            services.impermanence-btrfs-rolling-root = {
              description = "Archiving existing BTRFS root subvolume and creating a fresh one";
              # Specify dependencies explicitly
              unitConfig.DefaultDependencies = false;
              # The script needs to run to completion before this service is done
              serviceConfig = {
                Type = "oneshot";
                # NOTE: to be able to see errors in your script do this
                # StandardOutput = "journal+console";
                # StandardError = "journal+console";
              };
              # This service is required for boot to succeed
              requiredBy = [ "initrd.target" ];
              # Should complete before any file systems are mounted
              before = [ "sysroot.mount" ];

              # Wait until the root device is available
              # If you're altering a different device, specify its device unit explicitly.
              # see: systemd-escape(1)
              requires = [ "initrd-root-device.target" ];
              after = [
                "initrd-root-device.target"
                # Allow hibernation to resume before trying to alter any data
                "local-fs-pre.target"
              ];

              # The body of the script. Make your changes to data here
              script = ''
                BTRFS_TMP=/btrfs_tmp
                mkdir "$BTRFS_TMP"
                mount ${cfg.device} "$BTRFS_TMP"

                # Helper Functions #
                delete_subvolume_recursively() {
                    IFS=$'\n'
                    for i in $(btrfs subvolume list -o "$1" | cut -f 9- -d ' '); do
                        delete_subvolume_recursively "$BTRFS_TMP/$i"
                    done
                    btrfs subvolume delete "$1"
                }


                # Check if a root exists and back it up to a new subvolume with the timestamp of last modification as its name.
                if [[ -e "$BTRFS_TMP/root" ]]; then
                    timestamp=$(date --date="@$(stat -c %Y "$BTRFS_TMP/root")" "+%Y-%m-%d_%H:%M:%S") # %Y - time of last data modification, seconds since Epoch
                    mkdir -p "$BTRFS_TMP/old_roots"
                    mv "$BTRFS_TMP/root" "$BTRFS_TMP/old_roots/$timestamp"
                    # Count its age from now: its own time is about when it was booted, so after a long uptime it would be deleted right below.
                    touch "$BTRFS_TMP/old_roots/$timestamp"
                fi

                # Delete subvolume older than ${toString cfg.keepOldRootsDays} days
                for i in $(find "$BTRFS_TMP/old_roots/" -mindepth 1 -maxdepth 1 -mtime +${toString cfg.keepOldRootsDays}); do
                    delete_subvolume_recursively "$i"
                done

                # create new root
                btrfs subvolume create "$BTRFS_TMP/root"

                # unmount filesystem
                umount "$BTRFS_TMP"
              '';
            };
            extraBin = {
              "mkdir" = "${pkgs.coreutils}/bin/mkdir";
              "date" = "${pkgs.coreutils}/bin/date";
              "stat" = "${pkgs.coreutils}/bin/stat";
              "mv" = "${pkgs.coreutils}/bin/mv";
              "touch" = "${pkgs.coreutils}/bin/touch";
              "find" = "${pkgs.findutils}/bin/find";
              "btrfs" = "${pkgs.btrfs-progs}/bin/btrfs";
              # mount & umount already exist
            }; # NOTE: path = [...]; doesnt work for initrd, use full paths in your script or extraBin
          };

          fileSystems."/persist".neededForBoot = true;

          # The first boot after an install: /persist has no machine-id yet and the symlink to it would dangle, so systemd found none and D-Bus failed.
          # As in preservation's docs ("Compatibility with systemd's ConditionFirstBoot"): systemd replaces "uninitialized" with a new ID on a tmpfs over the file, and the service writes that one to /persist.
          boot.initrd.systemd.tmpfiles.settings.preservation."/sysroot/persist/etc/machine-id".f.argument =
            "uninitialized";
          systemd.services.systemd-machine-id-commit = {
            unitConfig.ConditionPathIsMountPoint = [
              ""
              "/persist/etc/machine-id"
            ];
            serviceConfig.ExecStart = [
              ""
              "systemd-machine-id-setup --commit --root /persist"
            ];
          };

          preservation = {
            enable = true;

            preserveAt."/persist" = {
              files = [
                {
                  # NOTE: see https://github.com/nix-community/preservation/commit/b8f8a137d9e28ba3166b956451d2cea184533962
                  # auto-generated machine ID
                  file = "/etc/machine-id";
                  inInitrd = true;
                  how = "symlink";
                  configureParent = true;
                }
              ]
              ++ cfg.files;
              # Several modules may declare the same directory (e.g. /var/lib/acme); it is bound once.
              directories = lib.unique (
                cfg.directories
                ++ [
                  "/var/log"
                  {
                    # Before the activation creates the users: mounted later, it would hide the allocations made at boot.
                    directory = "/var/lib/nixos";
                    inInitrd = true;
                  }
                  "/var/lib/systemd"
                ]
              );
            };
          };
        };
      };
  };
}
