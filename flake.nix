{
  description = "Kris' NixOS Configurations";

  inputs = {
    # Official NixOS package source. For unstable use nixos-unstable branch here.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-23.05";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
  };

  outputs = {
    self,
    nixpkgs,
    nixos-hardware,
  }: let
    system = "x86_64-linux";
  in {
    # For formatting with `nix fmt`
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

    # System configurations
    nixosConfigurations = {
      pc = nixpkgs.lib.nixosSystem {
        inherit system;

        modules = [
          ./common
          ./pc
        ];
      };

      laptop = nixpkgs.lib.nixosSystem {
        inherit system;

        modules = [
          ./common
          ./laptop
          nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
        ];
      };
    };
  };
}
