{lib, ...}: {
  # darling erasure
  boot.initrd.postDeviceCommands = lib.mkAfter ''
    mkdir /btrfs_tmp
    mount /dev/mapper/crypted /btrfs_tmp
    if [[ -e /btrfs_tmp/root ]]; then
        mkdir -p /btrfs_tmp/old_roots
        timestamp=$(date --date="@$(stat -c %Y /btrfs_tmp/root)" "+%Y-%m-%-d_%H:%M:%S")
        mv /btrfs_tmp/root "/btrfs_tmp/old_roots/$timestamp"
    fi

    delete_subvolume_recursively() {
        IFS=$'\n'
        for i in $(btrfs subvolume list -o "$1" | cut -f 9- -d ' '); do
            delete_subvolume_recursively "/btrfs_tmp/$i"
        done
        btrfs subvolume delete "$1"
    }

    for i in $(find /btrfs_tmp/old_roots/ -maxdepth 1 -mtime +30); do
        delete_subvolume_recursively "$i"
    done

    btrfs subvolume create /btrfs_tmp/root
    umount /btrfs_tmp
  '';

  # programs.fuse.userAllowOther = true;

  fileSystems."/persist".neededForBoot = true;
  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      {
        directory = "/etc/nixos";
        user = "kristian";
        mode = "u=rwx,g=rx,o=rx";
      }
      "/var/log"
      "/var/lib/bluetooth"
      "/var/lib/nixos"
      "/var/lib/systemd/coredump"
      "/etc/NetworkManager/system-connections"
      "/etc/cups"
      "/var/lib/tailscale"
      "/var/lib/libvirt"
    ];
    files = [
      "/etc/machine-id"
      {
        file = "/var/keys/secret_file";
        parentDirectory = {mode = "u=rwx,g=,o=";};
      }
    ];

    users."kristian" = {
      files = [
        ".config/monitors.xml"
      ];

      directories = [
        ########
        # Home #
        ########
        "Documents"
        "Downloads"
        "Code"
        "Music"
        "Pictures"
        "Videos"

        "VirtualBox VMs"

        # Key Storage #
        {
          directory = ".gnupg";
          mode = "0700";
        }
        {
          directory = ".ssh";
          mode = "0700";
        }
        {
          directory = ".local/share/keyrings";
          mode = "0700";
        }
        ".config/VirtualBox"

        # Syncthing #
        "Sync"
        ".config/syncthing"

        # Keepass #
        ".config/keepassxc"
        ".cache/keepassxc"

        # Firefox #
        ".mozilla"
        ".cache/mozilla"

        # Thunderbird #
        ".thunderbird"
        ".cache/thunderbird"

        # OBS #
        ".config/obs-studio"

        # Mullvad VPN #
        ".config/Mullvad VPN"

        # Lutris #
        "Games"
        ".local/share/lutris"

        ##########
        # System #
        ##########

        # Audio Settings #
        ".local/state/wireplumber"

        # GNOME #
        ".config/gtk-3.0" # Nautilus bookmarks
        ".config/gtk-4.0"

        #################
        # Communication #
        #################
        ".config/vesktop"
        ".local/share/TelegramDesktop"
        ".config/Signal"
        ".config/Element"
        ".config/DeltaChat"

        ###############
        # Development #
        ###############
        ".local/share/direnv"

        # VSCode #
        ".config/Code/User"

        #################
        # Entertainment #
        #################
        ".config/spotify"
        ".cache/spotify"

        ##########
        # Gaming #
        ##########
        ".local/share/Steam"
        ".local/share/PrismLauncher"
        ".local/share/osu"
      ];
    };
  };
}
