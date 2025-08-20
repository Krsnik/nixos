{
  self,
  inputs,
  nixos-hardware,
  nixpkgs-unstable,
  disko,
  impermanence,
  nur,
  vscode-extensions,
  cloudns,
  outage-detector,
  callWithInputs,
}:
let
  inherit (inputs.nixpkgs.lib) nixosSystem;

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
        self.overlays.lib # add own lib
        self.overlays.pkgs # add all own packages
        self.overlays.unstable # add unstable branch
        self.overlays.citrix_workspace

        nur.overlays.default
        vscode-extensions.overlays.default
      ];
    };

  makeDesktopNixosSystem =
    {
      systemConfiguration,
      homeConfiguration,
      system ? "x86_64-linux",
      extraModules ? [ ],
    }:
    nixosSystem {
      inherit system;
      pkgs = nixpkgs system;

      modules = [
        systemConfiguration
        {
          nix.registry = {
            "self".flake = self;
            "stable".flake = inputs.nixpkgs;
            "unstable".flake = nixpkgs-unstable;
          };
        }
        disko.nixosModules.default
        impermanence.nixosModules.impermanence
        inputs.home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.users."kristian" = callWithInputs homeConfiguration { };
          home-manager.backupFileExtension = "bak";
        }
      ]
      ++ extraModules;
    };

  makeVPSNixosSystem =
    {
      systemConfiguration,
      system ? "x86_64-linux",
      extraModules ? [ ],
    }:
    nixosSystem {
      inherit system;
      modules = [
        systemConfiguration
      ]
      ++ extraModules;
    };
in
rec {
  pc = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/pc;
    homeConfiguration = ../home/pc;
  };

  x1 = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/x1;
    homeConfiguration = ../home/x1;
  };

  c13 = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/c13;
    homeConfiguration = ../home/c13;
    extraModules = [ nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd ];
  };

  mailserver = makeVPSNixosSystem {
    systemConfiguration = ./vps/mailserver;
    extraModules = [ inputs.mailserver.nixosModule ];
  };

  testdata = makeVPSNixosSystem {
    systemConfiguration = ./vps/testdata;
    extraModules = [ inputs.testdata.nixosModules.default ];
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
      cloudns.nixosModules.default
      outage-detector.nixosModules.default
    ];
  };

  offsite-minimal = nixosSystem {
    system = "aarch64-linux";

    modules = [
      ./raspberrypi/common
      nixos-hardware.nixosModules.raspberry-pi-4
    ];
  };

  offsite-full = offsite-minimal.extendModules {
    modules = [
      ./raspberrypi/offsite
      cloudns.nixosModules.default
      outage-detector.nixosModules.default
    ];
  };
}
