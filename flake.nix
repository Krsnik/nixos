{
  description = "Kris' NixOS Flake";

  inputs = {
    # Official NixOS package source. For unstable use nixos-unstable branch here.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-23.05";

    # home-manager, used for managing user configuration
    home-manager = {
      url = "github:nix-community/home-manager/release-23.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hyprland Window Manager
    hyprland = {
      url = "github:hyprwm/Hyprland";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nix User Repository
    nur.url = github:nix-community/NUR;

    # Zig
    inputs.zig.url = "github:mitchellh/zig-overlay";
  };

  outputs = { self
            , nixpkgs
	    , home-manager
	    , hyprland
	    , nur
	    , zig
	    , ...
            }@inputs:
  {
    nixosConfigurations = {
      nixos = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        modules = [
          ./configuration.nix
	  {
	    _module.args = { };
	  }

          {
	    nixpkgs.overlays = [
              hyprland.overlays.default # Adds waybar-hyprland
	      zig.overlay.default
            ];
	  }

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.kristian = import ./home;
            home-manager.extraSpecialArgs = { inherit inputs; };
          }

	  hyprland.nixosModules.default
	  {
	    programs.hyprland.enable = true;
	    programs.hyprland.xwayland.enable = true;
	    programs.hyprland.nvidiaPatches = true;
	  }

          nur.nixosModules.nur
	];
      };
    };
  };
}
