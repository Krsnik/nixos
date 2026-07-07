{
  inputs,
  self,
  config,
  ...
}:
{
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
            config.flake.nixosModules.audio
            config.flake.nixosModules.common
            config.flake.nixosModules.desktop
            config.flake.nixosModules.impermanence
            config.flake.nixosModules.nix
            config.flake.nixosModules.packages
            config.flake.nixosModules.printing
            config.flake.nixosModules.syncthing
            config.flake.nixosModules.virtualisation
            config.flake.nixosModules.vpn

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
