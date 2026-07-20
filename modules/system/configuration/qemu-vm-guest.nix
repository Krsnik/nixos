{
  flake = {
    nixosModules.qemu-vm-guest = {
      boot.loader = {
        # TrueNAS/bhyve VMs can lose EFI NVRAM entries; avoid depending on them.
        efi.canTouchEfiVariables = false;
        systemd-boot.enable = true;
      };

      boot.initrd.systemd.enable = true;

      # Ensure boot logs are visible on serial console and keep VGA as fallback.
      boot.kernelParams = [
        "console=tty0"
        "console=ttyS0,115200n8"
      ];

      # Improve hypervisor <-> guest lifecycle signaling (shutdown/reboot state)
      # so VM managers can detect a graceful guest shutdown reliably.
      services.qemuGuest.enable = true;
      systemd.services.qemu-guest-agent.wantedBy = [ "multi-user.target" ];
    };
  };
}
