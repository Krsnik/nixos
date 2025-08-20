{
  mkShellNoCC,
  deploy-rs,
  wireguard-tools,
  magic-wormhole,
}:
mkShellNoCC {
  packages = [
    deploy-rs
    wireguard-tools
    magic-wormhole
  ];
}
