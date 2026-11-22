{ self, ... }: {
  flake = {
    nixosModules.c13-disko = self.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "8G";
    };
  };
}
