{
  flake = {
    nixosModules.hypervisor-gpu = {
      networking.hostName = "hypervisor-gpu";

      swapDevices = [
        {
          device = "/var/lib/swapfile";
          size = 8 * 1024;
        }
      ];
    };
  };
}
