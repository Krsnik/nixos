{
  flake = {
    nixosModules.t490-hardware-configuration =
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
          hardware.info = "ThinkPad T490";
          interfaces.wlp0s20f3.physicalConnections = [ (config.lib.topology.mkConnection "gateway" "Wi-Fi") ];
        };

        boot.loader = {
          efi.canTouchEfiVariables = true;

          limine = {
            enable = true;
            maxGenerations = 100;
          };
        };

        boot.initrd.availableKernelModules = [
          "xhci_pci"
          "nvme"
          "usb_storage"
          "sd_mod"
          "sdhci_pci"
        ];
        boot.initrd.kernelModules = [ ];
        boot.kernelModules = [ "kvm-intel" ];
        boot.extraModulePackages = [ ];

        networking.useDHCP = lib.mkDefault true;

        nixpkgs.hostPlatform = "x86_64-linux";
        hardware.cpu.intel.updateMicrocode = config.hardware.enableRedistributableFirmware;
      };
  };
}
