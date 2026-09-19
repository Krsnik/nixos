args: {
  flake = {
    nixosModules.homebase-hardware-configuration = { modulesPath, config, ... }: {
      imports = [
        (modulesPath + "/profiles/qemu-guest.nix")
        args.config.flake.nixosModules.qemu-vm-guest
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

      # NOTE: Get rid of the evaluation warning about system.stateVersion not being set.
      # Since this is an impermanent vm, the state version does not have any significance.
      system.stateVersion = config.system.nixos.release;
    };
  };
}
