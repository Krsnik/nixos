{
  inputs,
  pkgs,
}: let
  mkShellNoCC = pkgs.mkShellNoCC;
in {
  default = mkShellNoCC {
    packages = with pkgs; [
      deploy-rs
      wireguard-tools
      magic-wormhole
    ];
  };

  first-install = mkShellNoCC {
    packages = [
      inputs.disko.packages.${pkgs.system}.default
    ];
  };

  dconf = mkShellNoCC {
    packages = with pkgs; [
      dconf2nix
    ];
  };
}
