{ inputs, ... }: {
  flake = {
    nixosModules.virtualisation = {
      # For cross-compilations with other machine architectures
      boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

      # https://nixos.wiki/wiki/Virt-manager
      virtualisation.libvirtd.enable = true;
      programs.virt-manager.enable = true;
      users.extraGroups."libvirt".members = [ "kristian" ];

      virtualisation.virtualbox.host.enable = true;
      users.extraGroups."vboxusers".members = [ "kristian" ];
      # virtualisation.virtualbox.host.enableExtensionPack = true;

      # Docker
      virtualisation.docker.enable = true;
      virtualisation.docker.storageDriver = "btrfs";
      users.users."kristian".extraGroups = [ "docker" ];
      virtualisation.docker.rootless = {
        enable = true;
        setSocketVariable = true;
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/libvirt"
        ];
        users."kristian" = {
          directories = [
            ".docker"
          ];
        };
      };
    };
  };
}
