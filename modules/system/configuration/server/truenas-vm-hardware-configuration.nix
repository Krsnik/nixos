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

      # Static leases on the router, so a link-local fallback address is never useful here.
      # With it, dhcpcd counts as online as soon as it gives up on a slow lease (e.g. one that expired while the VM was off),
      # and the NFS mounts then start from 169.254.x.x, which the NAS doesn't answer, and hang until their timeout.
      networking.dhcpcd.extraConfig = "noipv4ll";
      # Online only with the IPv4 lease: with the default (any), the DHCPv6 reply alone made it online while the IPv4
      # address was still being probed, and the NFS mounts to the NAS (IPv4) failed with "Network is unreachable".
      networking.dhcpcd.wait = "ipv4";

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
