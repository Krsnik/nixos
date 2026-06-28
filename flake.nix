{
  description = "Kris' NixOS Configurations";

  inputs = {

    import-tree.url = "github:denful/import-tree";

    flake-parts.url = "github:hercules-ci/flake-parts";

    flake-parts-lib-module = {
      url = "github:meallia/flake-parts-lib-module";
      inputs.flake-parts.follows = "flake-parts";
    };

    # Core System
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    impermanence.url = "github:nix-community/impermanence";

    preservation.url = "github:nix-community/preservation"; # TODO

    # For deployment on remove machines
    deploy-rs.url = "github:serokell/deploy-rs";

    # Secrets Management #
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Mailserver
    # Don't overwrite nixpkgs to ensure stability
    mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver/nixos-26.05";

    # Home Manager
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wallpaper = {
      url = "github:lunik1/nix-wallpaper";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:Mic92/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vscode-extensions = {
      # TODO: switch to master
      # NOTE: Specific commit for copilot-chat extension
      url = "github:nix-community/nix-vscode-extensions?rev=517e9639fc0830315bb88af02d5dcacfb96aa342";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spicetify = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    cloudns = {
      url = "git+http://git.krsnik.at/Kristian/cloudns";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    outage-detector = {
      url = "git+http://git.krsnik.at/Kristian/outage-detector";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    doomemacsSource = {
      url = "github:doomemacs/doomemacs";
      flake = false;
    };

    rhythia = {
      url = "git+http://git.krsnik.at/Kristian/rhythia?ref=flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-topology = {
      url = "github:oddlama/nix-topology";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
  # outputs =
  #   {
  #     self,
  #     nixpkgs,
  #     ...
  #   }@inputs:
  #   let
  #     inherit (builtins) intersectAttrs functionArgs mapAttrs;
  #     inherit (nixpkgs.lib) genAttrs;

  #     supportedSystems = [ "x86_64-linux" ];
  #     forAllSystems = genAttrs supportedSystems;
  #     pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});

  #     # https://github.com/NixOS/nixpkgs/commit/fd268b4852d39c18e604c584dd49a611dc795a9b#diff-b3ee5c3056f3e01075c3051db83fc85f78b5707f3d888e931cd7bc08ce7d0c00R87
  #     # NOTE: removed 'makeOverridable' as this adds an extra function 'override' to the atterSet, which messes up other tool's expectations.
  #     callPackageWith =
  #       autoArgs: fn: args:
  #       let
  #         f = import fn;
  #       in
  #       f ((intersectAttrs (functionArgs f) autoArgs) // args);

  #     callWithInputs = callPackageWith (inputs // { inherit inputs callWithInputs; });
  #     callWithInputsAndPackages =
  #       system:
  #       callPackageWith (
  #         pkgs.${system}
  #         // inputs
  #         // {
  #           inherit
  #             system
  #             inputs
  #             callWithInputs
  #             callWithInputsAndPackages
  #             ;
  #         }
  #       );
  #   in
  #   {
  #     # System configurations `sudo nixos-rebuild --flake .#<system>`
  #     nixosConfigurations = callWithInputs ./systems { };

  #     # Library functions written in pure nix
  #     lib = import ./lib;

  #     # Packages
  #     packages = forAllSystems (system: callWithInputsAndPackages system ./packages { });

  #     # Packages Library
  #     pkgs-lib = forAllSystems (system: pkgs.${system}.callPackage ./pkgs-lib { });

  #     # For package overlays
  #     overlays = callWithInputs ./overlays { };

  #     # RaspberryPi images. Build with `nix build .#images.<rpi-system>`
  #     images = callWithInputs ./images { };

  #     # For local build and remote deployment via `deploy .#<system>`
  #     deploy = callWithInputs ./deploy { };

  #     # This is highly advised, and will prevent many possible mistakes
  #     checks = mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) inputs.deploy-rs.lib;

  #     # For formatting with `nix fmt`
  #     formatter = forAllSystems (system: pkgs.${system}.nixfmt);

  #     # For build tools like `deploy-rs`
  #     devShells = forAllSystems (system: callWithInputsAndPackages system ./shells { });

  #     # For use with `nix flake init --template </path/to/this/flake>#<template>` or
  #     # `nix flake new --template .#<template> /path/to/project`
  #     templates = import ./templates;

  #     topology = forAllSystems (
  #       system:
  #       import inputs.nix-topology {
  #         pkgs = import nixpkgs {
  #           inherit system;
  #           overlays = [ inputs.nix-topology.overlays.default ];
  #         };
  #         modules = [
  #           { inherit (self) nixosConfigurations; }
  #         ];
  #       }
  #     );
  #   };
}
