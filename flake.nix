{
  description = "Kris' NixOS Configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-23.11";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    deploy-rs.url = "github:serokell/deploy-rs";

    dyn-gandi = {
      url = "git+http://git.krsnik.at/Kristian/dyn-gandi";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    outage-detector = {
      url = "git+http://git.krsnik.at/Kristian/outage-detector";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nixos-hardware,
    deploy-rs,
    dyn-gandi,
    outage-detector,
  }: let
    supportedSystems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
  in {
    # System configurations
    nixosConfigurations = let
      commonModules = [
        ./systems/desktop/common
      ];
    in {
      pc = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        modules =
          [
            ./systems/desktop/pc
          ]
          ++ commonModules;
      };

      laptop = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        modules =
          [
            ./systems/desktop/laptop
            nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
          ]
          ++ commonModules;
      };

      homebase-minimal = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";

        modules = [
          ./systems/raspberrypi/common
        ];
      };

      homebase-full = self.nixosConfigurations.homebase-minimal.extendModules {
        modules = [
          ./systems/raspberrypi/homebase
          dyn-gandi.nixosModules.default
          outage-detector.nixosModules.default
        ];
      };

      offsite-minimal = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";

        modules = [
          ./systems/raspberrypi/common
          nixos-hardware.nixosModules.raspberry-pi-4
        ];
      };

      offsite-full = self.nixosConfigurations.offsite-minimal.extendModules {
        modules = [
          ./systems/raspberrypi/offsite
          dyn-gandi.nixosModules.default
          outage-detector.nixosModules.default
        ];
      };
    };

    images = {
      homebase-minimal = (self.nixosConfigurations.homebase-minimal.extendModules {modules = ["${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"];}).config.system.build.sdImage;
      homebase-full = (self.nixosConfigurations.homebase-full.extendModules {modules = ["${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"];}).config.system.build.sdImage;

      offsite-minimal = (self.nixosConfigurations.offsite-minimal.extendModules {modules = ["${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"];}).config.system.build.sdImage;
      offsite-full = (self.nixosConfigurations.offsite-full.extendModules {modules = ["${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"];}).config.system.build.sdImage;
    };

    # For local build and rmeote deplyment via `deploy .#homebase`
    deploy.nodes = {
      homebase = {
        hostname = "10.0.0.100";
        profiles.system = {
          # This is the user that the profile will be deployed to (will use sudo if not the same as above).
          # If `sshUser` is specified, this will be the default (though it will _not_ default to your own username)
          user = "root";

          # This is the user that deploy-rs will use when connecting.
          sshUser = "kristian";

          # If the previous profile should be re-activated if activation fails.
          autoRollback = true;

          # There is a built-in feature to prevent you making changes that might render your machine unconnectable or unusuable,
          # which works by connecting to the machine after profile activation to confirm the machine is still available,
          # and instructing the target node to automatically roll back if it is not confirmed.
          magicRollback = true;

          # Fast connection to the node. If this is true, copy the whole closure instead of letting the node substitute.
          fastConnection = false;

          # Build the derivation on the target system.
          # Will also fetch all external dependencies from the target system's substituters.
          remoteBuild = false;

          path = deploy-rs.lib.aarch64-linux.activate.nixos self.nixosConfigurations.homebase-full;
        };
      };

      offsite = {
        hostname = "10.0.0.181";
        profiles.system = {
          user = "root";
          sshUser = "kristian";

          autoRollback = true;
          magicRollback = true;

          fastConnection = false;
          remoteBuild = false;

          path = deploy-rs.lib.aarch64-linux.activate.nixos self.nixosConfigurations.offsite-full;
        };
      };
    };

    # This is highly advised, and will prevent many possible mistakes
    checks = builtins.mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;

    # For formatting with `nix fmt`
    formatter = forAllSystems (system: pkgs.${system}.alejandra);

    # For build tools like `deploy-rs`
    devShells = forAllSystems (system: {
      default = pkgs.${system}.mkShellNoCC {
        packages = [
          deploy-rs.packages.${system}.default
          pkgs.${system}.wireguard-tools
          pkgs.${system}.magic-wormhole
        ];
      };
    });
  };
}
