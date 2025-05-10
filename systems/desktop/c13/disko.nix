{
  lib ? import ../../../lib,
  ...
}:
lib.diskSetup {
  device = "/dev/nvme0n1";
  ssd = true;
  swapCapacity = "8G";
}
