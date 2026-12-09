{ self, ... }: {
  flake = {
    # The VMs running on TrueNAS: homebase and the hypervisors (AMD host, nested KVM for the microVMs).
    nixosModules.truenas-vm-hardware-configuration = { config, modulesPath, ... }: {
      imports = [
        (modulesPath + "/profiles/qemu-guest.nix")
        self.nixosModules.qemu-vm-guest
      ];

      # A VM on the NAS, on its bridge.
      topology.self = {
        parent = "nas";
        guestType = "vm";
        interfaces.ens2 = {
          addresses = [ self.inventory.${config.networking.hostName}.ip ];
          physicalConnections = [ (config.lib.topology.mkConnection "nas" "enp6s0") ];
        };
      };

      boot.initrd.availableKernelModules = [
        "ata_piix"
        "uhci_hcd"
        "ahci"
        "virtio_pci"
        "sr_mod"
        "virtio_blk"
      ];
      boot.initrd.kernelModules = [ ];
      boot.kernelModules = [ "kvm-amd" ];
      boot.extraModprobeConfig = ''
        options kvm_amd nested=1
      '';
      boot.extraModulePackages = [ ];

      nixpkgs.hostPlatform = "x86_64-linux";
    };
  };
}
