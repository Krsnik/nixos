{
  inputs,
  system,
  pkgs,
}: let
  pkg = pkgs.${system};
  mkShellNoCC = pkg.mkShellNoCC;
in {
  default = mkShellNoCC {
    packages = with pkg; [
      inputs.deploy-rs.packages.${system}.default
      wireguard-tools
      magic-wormhole
    ];
  };

  first-install = mkShellNoCC {
    packages = [
      inputs.disko.packages.${system}.default
    ];
  };

  dconf = mkShellNoCC {
    packages = with pkg; [
      dconf2nix
    ];
  };
}
