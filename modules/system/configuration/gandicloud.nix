{
  flake = {
    nixosModules.gandicloud = { lib, modulesPath, ... }: {
      imports = [
        (modulesPath + "/profiles/qemu-guest.nix")
        # Reboots on a kernel panic; no emergency mode.
        (modulesPath + "/profiles/headless.nix")
      ];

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
      boot.kernelParams = [
        "console=tty1"
        "console=ttyS0"
      ];
      systemd.services."serial-getty@ttyS0" = {
        enable = true;
        wantedBy = [ "multi-user.target" ];
        serviceConfig.Restart = "always";
      };

      boot.loader.timeout = 1;
      boot.loader.grub.extraConfig = ''
        serial --unit=1 --speed=115200 --word=8 --parity=no --stop=1
        terminal_output console serial
        terminal_input console serial
      '';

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
