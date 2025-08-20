{ mkShellNoCC, dconf2nix }:
mkShellNoCC {
  packages = [
    dconf2nix
  ];
}
