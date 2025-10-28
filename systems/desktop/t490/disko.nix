{ self, ... }:
let
  inherit (self.lib) diskSetup;
in
diskSetup {
  device = "/dev/nvme0n1";
  ssd = true;
  swapCapacity = "32G";
}
