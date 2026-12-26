{ self, ... }: {
  flake = {
    # The workstations' wiped root (impermanent-root) on their LUKS volume; home directories add their own entries
    # (preservation.preserveAt."/persist".users.kristian in the home modules).
    nixosModules.impermanence = { config, ... }: {
      imports = [ self.nixosModules.impermanent-root ];

      impermanent-root = {
        device = "/dev/mapper/crypted";
        directories = [
          {
            directory = "/etc/nixos";
            user = config.users.users.kristian.name;
          }
          "/etc/NetworkManager/system-connections"
          "/var/lib/bluetooth"
        ];
      };

      # Keep the bind mounts out of the file managers.
      preservation.preserveAt."/persist".commonMountOptions = [
        "x-gvfs-hide"
        "x-gdu.hide"
      ];
    };
  };
}
