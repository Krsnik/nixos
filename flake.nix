{
  description = "Kris' NixOS Configurations";

  inputs = {
    # Core System
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-24.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    impermanence = {
      url = "github:nix-community/impermanence";
    };

    # Mailserver
    # Don't overwrite nixpkgs to ensure stability
    mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver/nixos-24.05";

    # Testdata
    testdata = {
      url = "git+https://git.krsnik.at/Kristian/testdata";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Home Manager
    home-manager = {
      url = "github:nix-community/home-manager/release-24.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
    };

    wallpaper = {
      url = "github:lunik1/nix-wallpaper";
      # inputs.nixpkgs.follows = "nixpkgs"; # had to comment out because of a conflict # TODO: uncomment
    };

    nix-index-database = {
      url = "github:Mic92/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spicetify = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    starc = {
      url = "git+https://git.krsnik.at/Kristian/starc-flake.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    scanned-image-extractor = {
      url = "git+https://git.krsnik.at/Kristian/scanned-image-extractor.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Raspberry PIs
    deploy-rs.url = "github:serokell/deploy-rs";

    cloudns = {
      url = "git+http://git.krsnik.at/Kristian/cloudns";
      # inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    outage-detector = {
      url = "git+http://git.krsnik.at/Kristian/outage-detector";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      ...
    }@inputs:
    let
      supportedSystems = [ "x86_64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
    in
    {
      # System configurations `sudo nixos-rebuild --flake .#<system>`
      nixosConfigurations = import ./systems { inherit inputs; };

      # Library functions written in pure nix
      lib = import ./lib;

      # Packages
      packages = forAllSystems (
        system:
        import ./packages {
          pkgs = pkgs.${system};
        }
      );

      # Packages
      pkgs-lib = forAllSystems (
        system:
        import ./pkgs-lib {
          pkgs = pkgs.${system};
        }
      );

      # For package overlays
      overlays = import ./overlays { inherit inputs; };

      # RaspberryPi images. Build with `nix build .#images.<rpi-system>`
      images = import ./images { inherit inputs; };

      # For local build and remeote deplyment via `deploy .#<system>`
      deploy = import ./deploy { inherit inputs; };

      # This is highly advised, and will prevent many possible mistakes
      checks = builtins.mapAttrs (
        system: deployLib: deployLib.deployChecks self.deploy
      ) inputs.deploy-rs.lib;

      # For formatting with `nix fmt`
      formatter = forAllSystems (system: pkgs.${system}.alejandra);

      # For build tools like `deploy-rs`
      devShells = forAllSystems (
        system:
        import ./shells {
          inherit inputs;
          pkgs = pkgs.${system};
        }
      );

      # For use with `nix flake init --template </path/to/this/flake>#<template>` or
      # `nix flake new --template .#<template> /path/to/project`
      templates = import ./templates { };
    };
}
