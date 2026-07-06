{ self, ... }:
{
  flake = {
    nixosModules.pc-disko = self.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "16G";
    };
  };
}
