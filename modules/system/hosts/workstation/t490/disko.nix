{ config, ... }: {
  flake = {
    nixosModules.t490-disko = config.flake.lib.diskSetup {
      device = "/dev/nvme0n1";
      ssd = true;
      swapCapacity = "32G";
    };
  };
}
