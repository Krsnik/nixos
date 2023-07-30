{
  description = "Kris' NixOS Flake";

  inputs = {
    # Official NixOS package source. For unstable use nixos-unstable branch here.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-23.05";
  };

  outputs = {
    self,
    nixpkgs,
  } @ inputs: let
    system = "x86_64-linux";
  in {
    # For formatting with `nix fmt`
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

    # System configurations
    nixosConfigurations = {
      nixos = nixpkgs.lib.nixosSystem {
        inherit system;

        modules = [
          ./configuration.nix
        ];
      };
    };
  };
}
