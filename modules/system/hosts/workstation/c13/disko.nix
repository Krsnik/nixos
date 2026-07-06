{ config, ... }: {
  flake = {
    nixosModules.c13-disko = config.flake.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "8G";
    };
  };
}
