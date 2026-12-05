{ self, ... }: {
  flake = {
    # The VMs running on TrueNAS: homebase and the hypervisors (AMD host, nested KVM for the microVMs).
    nixosModules.truenas-vm-hardware-configuration = { modulesPath, ... }: {
      imports = [
        (modulesPath + "/profiles/qemu-guest.nix")
        self.nixosModules.qemu-vm-guest
      ];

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
