{ inputs }:
let
  nixosSystem = inputs.nixpkgs.lib.nixosSystem;

  nixpkgs =
    system:
    let
      allowUnfreePredicate =
        pkg:
        builtins.elem (inputs.nixpkgs.lib.getName pkg) [
          ##########
          # System #
          ##########

          # Nvidia #
          "nvidia-x11"
          "nvidia-settings"
          # Cuda
          "cuda_cudart"
          "libcublas"
          "cuda_cccl"
          "cuda_nvcc"

          # Steam #
          "steam"
          "steam-original"
          "steam-run"
          "steam-unwrapped"

          # osu #
          "osu-lazer-bin"

          # VirtualBox #
          "Oracle_VM_VirtualBox_Extension_Pack"

          ###############################
          # Installed with Home Manager #
          ###############################
          "spotify"
          "vscode"
          "davinci-resolve"
          "vscode-extension-ms-python-vscode-pylance"

          # Work #
          "citrix-workspace"
        ];
    in
    import inputs.nixpkgs {
      inherit system;

      config = {
        allowUnfree = false;
        inherit allowUnfreePredicate;

        permittedInsecurePackages = [
          "electron-30.5.1"
        ];
      };

      overlays = [
        inputs.self.overlays.lib # add own lib
        inputs.self.overlays.pkgs # add all own packages
        inputs.self.overlays.unstable # add unstable branch
        inputs.self.overlays.citrix_workspace

        inputs.nur.overlays.default
        inputs.vscode-extensions.overlays.default
      ];
    };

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
  ];
in
rec {
  pc = nixosSystem rec {
    system = "x86_64-linux";
    pkgs = nixpkgs system;

    modules = [
      ./desktop/pc
      inputs.home-manager.nixosModules.home-manager
      {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.users."kristian" = import ../home/pc { inherit inputs system; };
        home-manager.backupFileExtension = "bak";
      }
    ] ++ commonModules;
  };

  x1 = nixosSystem rec {
    system = "x86_64-linux";
    pkgs = nixpkgs system;

    modules = [
      ./desktop/x1
      inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
      inputs.home-manager.nixosModules.home-manager
      {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.users."kristian" = import ../home/x1 { inherit inputs system; };
        home-manager.backupFileExtension = "bak";
      }
    ] ++ commonModules;
  };

  c13 = nixosSystem rec {
    system = "x86_64-linux";
    pkgs = nixpkgs system;

    modules = [
      ./desktop/c13
      inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd
      inputs.home-manager.nixosModules.home-manager
      {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.users."kristian" = import ../home/c13 { inherit inputs system; };
        home-manager.backupFileExtension = "bak";
      }
    ] ++ commonModules;
  };

  mailserver = nixosSystem {
    system = "x86_64-linux";

    modules = [
      ./vps/mailserver

      inputs.mailserver.nixosModule
    ];
  };

  testdata = nixosSystem {
    system = "x86_64-linux";

    modules = [
      ./vps/testdata

      inputs.testdata.nixosModules.default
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
      inputs.cloudns.nixosModules.default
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
      inputs.cloudns.nixosModules.default
      inputs.outage-detector.nixosModules.default
    ];
  };
}
