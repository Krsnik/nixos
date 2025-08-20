{ ... }:
let
  inherit (import ../../../lib) diskSetup;
in
diskSetup {
  device = "/dev/nvme0n1";
  ssd = true;
  swapCapacity = "8G";
}
