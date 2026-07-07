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
  #   {

  #     # Library functions written in pure nix
  #     lib = import ./lib;

  #     # Packages
  #     packages = forAllSystems (system: callWithInputsAndPackages system ./packages { });

  #     # RaspberryPi images. Build with `nix build .#images.<rpi-system>`
  #     images = callWithInputs ./images { };

  #     # For local build and remote deployment via `deploy .#<system>`
  #     deploy = callWithInputs ./deploy { };

  #     # This is highly advised, and will prevent many possible mistakes
  #     checks = mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) inputs.deploy-rs.lib;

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
