{libs ? import ../../../libs, ...}:
libs.diskSetup {
  device = "/dev/nvme0n1";
  swapCapacity = "16G";
}
