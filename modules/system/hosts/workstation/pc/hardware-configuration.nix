{
  flake = {
    nixosModules.pc-hardware-configuration =
      {
        config,
        modulesPath,
        lib,
        ...
      }:
      {
        imports = [
          (modulesPath + "/installer/scan/not-detected.nix")
        ];

        # NetworkManager and tailscale configure the interfaces at runtime, so the topology can't extract them.
        topology.self = {
          interfaces.enp6s0.physicalConnections = [ (config.lib.topology.mkConnection "gateway" "LAN 3") ];
        };

        boot.loader = {
          efi.canTouchEfiVariables = true;

          limine = {
            enable = true;
            maxGenerations = 100;
          };
        };

        boot.initrd.availableKernelModules = [
          "nvme"
          "xhci_pci"
          "ahci"
          "usbhid"
          "usb_storage"
          "sd_mod"
          "sr_mod"
        ];
        boot.initrd.kernelModules = [ ];
        boot.kernelModules = [
          "kvm-amd"
          "v4l2loopback-dkms"
        ];
        boot.extraModulePackages = with config.boot.kernelPackages; [ v4l2loopback ];
        boot.supportedFilesystems = [ "ntfs" ];

        networking.useDHCP = lib.mkDefault true;

        nixpkgs.hostPlatform = "x86_64-linux";
        hardware.cpu.amd.updateMicrocode = config.hardware.enableRedistributableFirmware;
      };
  };
}
