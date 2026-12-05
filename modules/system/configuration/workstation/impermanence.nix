{ inputs, ... }: {
  flake = {
    nixosModules.impermanence = { config, pkgs, ... }: {
      imports = [
        inputs.preservation.nixosModules.default
      ];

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
            mount /dev/mapper/crypted "$BTRFS_TMP"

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
            fi

            # Delete subvolume older than 30 days
            for i in $(find "$BTRFS_TMP/old_roots/" -maxdepth 1 -mtime +30); do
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
          "find" = "${pkgs.findutils}/bin/find";
          "btrfs" = "${pkgs.btrfs-progs}/bin/btrfs";
          # mount & umount already exist
        }; # NOTE: path = [...]; doesnt work for initrd, use full paths in your script or extraBin
      };

      fileSystems."/persist".neededForBoot = true;

      preservation = {
        enable = true;

        preserveAt."/persist" = {
          commonMountOptions = [
            "x-gvfs-hide"
            "x-gdu.hide"
          ];
          files = [
            {
              # NOTE: see https://github.com/nix-community/preservation/commit/b8f8a137d9e28ba3166b956451d2cea184533962
              # auto-generated machine ID
              file = "/etc/machine-id";
              inInitrd = true;
              how = "symlink";
              configureParent = true;
            }
          ];
          directories = [
            {
              directory = "/etc/nixos";
              user = config.users.users.kristian.name;
            }
            "/etc/NetworkManager/system-connections"
            "/var/log"
            "/var/lib/bluetooth"
            "/var/lib/nixos"
            "/var/lib/systemd"
          ];
        };
      };
    };
  };
}
