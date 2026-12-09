{
  flake = {
    nixosModules.c13-hardware-configuration =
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
          interfaces.wlp1s0.physicalConnections = [ (config.lib.topology.mkConnection "gateway" "Wi-Fi") ];
        };

        boot.loader = {
          efi.canTouchEfiVariables = true;

          systemd-boot = {
            enable = true;
            configurationLimit = 100;
          };
        };

        boot.initrd.availableKernelModules = [
          "nvme"
          "xhci_pci"
          "usb_storage"
          "sd_mod"
          "sdhci_pci"
        ];
        boot.initrd.kernelModules = [ ];
        boot.kernelModules = [ "kvm-amd" ];
        boot.extraModulePackages = [ ];

        networking.useDHCP = lib.mkDefault true;

        nixpkgs.hostPlatform = "x86_64-linux";
        hardware.cpu.amd.updateMicrocode = config.hardware.enableRedistributableFirmware;
      };
  };
}
