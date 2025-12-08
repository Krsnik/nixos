{
  self,
  inputs,
  nixos-hardware,
  nixpkgs,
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
  inherit (builtins) elem;
  inherit (nixpkgs.lib) nixosSystem getName;

  makeNixpkgs =
    system:
    let
      allowUnfreePredicate =
        pkg:
        elem (getName pkg) [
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
          # "citrix-workspace" # TODO: marked as broken
        ];
    in
    import nixpkgs {
      inherit system;

      config = {
        inherit allowUnfreePredicate;

        allowUnfree = false;
      };

      overlays = [
        self.overlays.lib # add own lib
        self.overlays.pkgs # add all own packages
        self.overlays.unstable # add unstable branch
        # self.overlays.citrix_workspace # TODO: marked as broken

        nur.overlays.default
        vscode-extensions.overlays.default
      ];
    };

  specialArgs = { inherit self inputs; };

  makeDesktopNixosSystem =
    {
      system ? "x86_64-linux",
      systemConfiguration ? { },
      homeConfiguration ? { },
      extraModules ? [ ],
    }:
    nixosSystem rec {
      inherit specialArgs;

      pkgs = makeNixpkgs system;

      modules = [
        systemConfiguration
        {
          nix.registry = {
            "self".flake = self;
            "stable".flake = nixpkgs;
            "unstable".flake = nixpkgs-unstable;
          };
        }
        disko.nixosModules.default
        impermanence.nixosModules.impermanence
        inputs.home-manager.nixosModules.home-manager
        {
          home-manager = {
            extraSpecialArgs = specialArgs;
            useGlobalPkgs = true;
            useUserPackages = true;
            users."kristian" = callWithInputs homeConfiguration { };
            backupFileExtension = "bak";
          };
        }
      ]
      ++ extraModules;
    };

  makeVPSNixosSystem =
    {
      system ? "x86_64-linux",
      systemConfiguration ? { },
      extraModules ? [ ],
    }:
    nixosSystem {
      inherit specialArgs;
      modules = [
        { nixpkgs.hostPlatform = system; }
        systemConfiguration
      ]
      ++ extraModules;
    };

  makeRPiNixosSystem =
    {
      system ? "aarch64-linux",
      systemConfiguration ? { },
      extraModules ? [ ],
    }:
    makeVPSNixosSystem { inherit system systemConfiguration extraModules; };
in
rec {
  "pc" = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/pc;
    homeConfiguration = ../home/pc;
  };

  "x1" = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/x1;
    homeConfiguration = ../home/x1;
  };

  "c13" = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/c13;
    homeConfiguration = ../home/c13;
    extraModules = [ nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd ];
  };

  "t490" = makeDesktopNixosSystem {
    systemConfiguration = ./desktop/t490;
    homeConfiguration = ../home/t490;
    extraModules = [ nixos-hardware.nixosModules.lenovo-thinkpad-t490 ];
  };

  "mailserver" = makeVPSNixosSystem {
    systemConfiguration = ./vps/mailserver;
    extraModules = [ inputs.mailserver.nixosModule ];
  };

  "testdata" = makeVPSNixosSystem {
    systemConfiguration = ./vps/testdata;
    extraModules = [ inputs.testdata.nixosModules.default ];
  };

  "homebase-minimal" = makeRPiNixosSystem {
    systemConfiguration = ./raspberrypi/common;
  };

  "homebase" = homebase-minimal.extendModules {
    modules = [
      ./raspberrypi/homebase
      cloudns.nixosModules.default
      outage-detector.nixosModules.default
    ];
  };

  "offsite-minimal" = makeRPiNixosSystem {
    systemConfiguration = ./raspberrypi/common;
    extraModules = [ nixos-hardware.nixosModules.raspberry-pi-4 ];
  };

  "offsite" = offsite-minimal.extendModules {
    modules = [
      ./raspberrypi/offsite
      cloudns.nixosModules.default
      outage-detector.nixosModules.default
    ];
  };
}
