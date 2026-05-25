{
  mkShellNoCC,
  deploy-rs,
  wireguard-tools,
  magic-wormhole,
  sops,
  ssh-to-age,
  just,
  nix-output-monitor,
}:
mkShellNoCC {
  packages = [
    deploy-rs
    wireguard-tools
    magic-wormhole
    sops
    ssh-to-age
    just
    nix-output-monitor
  ];
}
