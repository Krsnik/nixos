{inputs}: let
  nixosSystem = inputs.nixpkgs.lib.nixosSystem;

  commonModules = [
    ./desktop/common

    {
      nix.registry = {
        "self".flake = inputs.self;
        "stable".flake = inputs.nixpkgs;
        "unstable".flake = inputs.nixpkgs-unstable;
      };
    }

    inputs.disko.nixosModules.default
    inputs.impermanence.nixosModules.impermanence

    {
      nixpkgs = {
        overlays = [
          inputs.vscode-extensions.overlays.default

          inputs.starc.overlays.default
          inputs.scanned-image-extractor.overlays.default

          ( # https://github.com/nix-community/home-manager/issues/1538#issuecomment-706627100
            final: prev: {
              unstable = import inputs.nixpkgs-unstable {
                system = final.system;
                # config.allowUnfreePredicate = _: true;
              };
            }
          )
        ];

        config = {
          allowUnfree = false;

          permittedInsecurePackages = [
            "electron-25.9.0"
          ];

          allowUnfreePredicate = pkg:
            builtins.elem (inputs.nixpkgs.lib.getName pkg) [
              ##########
              # Sytsem #
              ##########

              # Nvidia #
              "nvidia-x11"
              "nvidia-settings"

              # Steam #
              "steam"
              "steam-original"
              "steam-run"

              ###############################
              # Installed with Home Manager #
              ###############################
              "spotify"
              "vscode"
            ];
        };
      };
    }
  ];
in rec {
  pc = let
    system = "x86_64-linux";
  in
    nixosSystem {
      inherit system;

      modules =
        [
          ./desktop/pc
          inputs.home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users."kristian" = import ../home/pc {inherit inputs system;};
          }
        ]
        ++ commonModules;
    };

  x1 = let
    system = "x86_64-linux";
  in
    nixosSystem {
      inherit system;

      modules =
        [
          ./desktop/x1
          inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
          inputs.home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users."kristian" = import ../home/x1 {inherit inputs system;};
          }
        ]
        ++ commonModules;
    };

  c13 = let
    system = "x86_64-linux";
  in
    nixosSystem {
      inherit system;

      modules =
        [
          ./desktop/c13
          inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
          inputs.home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users."kristian" = import ../home/c13 {inherit inputs system;};
          }
        ]
        ++ commonModules;
    };

  mailserver = let
    system = "x86_64-linux";
  in
    nixosSystem {
      inherit system;

      modules = [
        ./vps/mailserver

        inputs.mailserver.nixosModule
      ];
    };

  testdata = let
    system = "x86_64-linux";
  in
    nixosSystem {
      inherit system;

      modules = [
        ./vps/testdata

        inputs.testdata.nixosModules.default
        {
          testdata = {
            enable = true;

            settings = {
              binds = [
                "0.0.0.0:9250"
              ];
              log = "-";
              buffer-size = 2097152; # 2MiB
              max-size = "2GB";
              keys = [
                "A1Testing"
              ];
              max-data = "1TB";
              database = "/home/kristian/testdata/database.json";
            };
          };
        }
      ];
    };

  homebase-minimal = nixosSystem {
    system = "aarch64-linux";

    modules = [
      ./raspberrypi/common
    ];
  };

  homebase-full = homebase-minimal.extendModules {
    modules = [
      ./raspberrypi/homebase
      inputs.dyn-gandi.nixosModules.default
      inputs.outage-detector.nixosModules.default
    ];
  };

  offsite-minimal = nixosSystem {
    system = "aarch64-linux";

    modules = [
      ./raspberrypi/common
      inputs.nixos-hardware.nixosModules.raspberry-pi-4
    ];
  };

  offsite-full = offsite-minimal.extendModules {
    modules = [
      ./raspberrypi/offsite
      inputs.dyn-gandi.nixosModules.default
      inputs.outage-detector.nixosModules.default
    ];
  };
}
