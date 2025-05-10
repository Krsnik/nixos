{ ... }:
{
  imports = [
    ./nginx
    ./cloudns.nix
    ./outage-detector.nix
    ./blocky.nix
    ./vpn
  ];
}
