{ self, ... }: {
  flake = {
    nixosModules.t490-disko = self.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "32G";
    };
  };
}
