{ self, ... }: {
  flake = {
    nixosModules.x1-disko = self.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "16G";
    };
  };
}
