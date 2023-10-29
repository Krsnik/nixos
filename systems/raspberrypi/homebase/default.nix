{...}: {
  imports = [
    ./nginx
    ./dyn-gandi.nix
    ./outage-detector.nix
    ./blocky.nix
    ./headscale.nix
    ./tailscale.nix
  ];
}
