{
  flake = {
    nixosModules.gandicloud = { lib, modulesPath, ... }: {
      imports = [ (modulesPath + "/virtualisation/openstack-config.nix") ];

      boot.initrd.kernelModules = [
        "xen-blkfront"
        "xen-tpmfront"
        "xen-kbdfront"
        "xen-fbfront"
        "xen-netfront"
        "xen-pcifront"
        "xen-scsifront"
      ];

      # Show debug kernel message on boot then reduce loglevel once booted
      boot.consoleLogLevel = 7;
      boot.kernel.sysctl."kernel.printk" = "4 4 1 7";

      # For "openstack console log show"
      boot.kernelParams = [ "console=ttyS0" ];
      systemd.services."serial-getty@ttyS0" = {
        enable = true;
        wantedBy = [ "multi-user.target" ];
        serviceConfig.Restart = "always";
      };

      # The disk layout is ours (server-disko, which also tells grub its disk), not the ext4 image openstack-config describes.
      boot.loader.grub.device = lib.mkForce "";
      boot.growPartition = lib.mkForce false;
      fileSystems."/" = {
        device = lib.mkForce "/dev/disk/by-partlabel/disk-main-root";
        fsType = lib.mkForce "btrfs";
        autoResize = lib.mkForce false;
      };

      # This is to get a prompt via the "openstack console url show" command
      systemd.services."getty@tty1" = {
        enable = lib.mkForce true;
        wantedBy = [ "multi-user.target" ];
        serviceConfig.Restart = "always";
      };

      # This is required to get an IPv6 address on our infrastructure
      networking.tempAddresses = "disabled";
    };
  };
}
