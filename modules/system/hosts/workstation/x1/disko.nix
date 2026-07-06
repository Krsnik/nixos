{ config, ... }: {
  flake = {
    nixosModules.x1-disko = config.flake.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "16G";
    };
  };
}
