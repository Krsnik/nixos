{libs ? import ../../../libs, ...}:
libs.diskSetup {
  device = "/dev/nvme0n1";
  ssd = true;
  swapCapacity = "16G";
}
