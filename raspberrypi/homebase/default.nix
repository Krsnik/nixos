{...}: {
  imports = [
    ./nginx
    ./dyn-gandi.nix
    ./outage-detector.nix
    ./wireguard.nix
    ./blocky.nix
  ];
}
