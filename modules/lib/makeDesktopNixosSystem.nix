{ inputs, self, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.makeDesktopNixosSystem =
      {
        system, # str
        hardwareConfiguration, # list[attrSet]
        extraSystemConfiguration ? [ ],
        extraHomeConfiguration ? [ ],
        extraOverlays ? [ ],
        extraAllowUnfreePredicate ? (_: false),
      }:
      inputs.nixpkgs.lib.nixosSystem {

        pkgs = import inputs.nixpkgs {
          inherit system;

          overlays = [
            inputs.nur.overlays.default
            inputs.vscode-extensions.overlays.default

            self.overlays.unstable
          ]
          ++ extraOverlays;

          config = {
            allowUnfree = true;
          };
        };

        modules =
          hardwareConfiguration
          ++ extraSystemConfiguration
          ++ [
            # Common Desktop System Configuration Modules #
            self.nixosModules.audio
            self.nixosModules.common
            self.nixosModules.desktop
            self.nixosModules.impermanence
            self.nixosModules.nix
            self.nixosModules.packages
            self.nixosModules.printing
            self.nixosModules.syncthing
            self.nixosModules.virtualisation
            self.nixosModules.vpn

            # Home Manager
            {
              imports = [
                inputs.home-manager.nixosModules.home-manager
              ];

              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                users.kristian.imports = extraHomeConfiguration;
                backupFileExtension = "bak";
              };
            }
          ];
      };
  };
}
