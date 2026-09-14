{ inputs, ... }: {
  flake = {
    nixosModules.virtualisation = { config, ... }: {
      # For cross-compilations with other machine architectures
      boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

      # https://nixos.wiki/wiki/Virt-manager
      virtualisation.libvirtd.enable = true;
      programs.virt-manager.enable = true;
      users.extraGroups."libvirt".members = [ config.users.users.kristian.name ];

      virtualisation.virtualbox.host.enable = true;
      users.extraGroups."vboxusers".members = [ config.users.users.kristian.name ];
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/libvirt"
        ];
      };
    };
  };
}
