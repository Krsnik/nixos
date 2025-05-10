{ ... }:
{
  imports = [
    ../common

    ./testdata.krsnik.at.nix
    ./wireguard.nix
  ];

  system.stateVersion = "23.11";
}
