{
  self,
  inputs,
  nixos-hardware,
  nixpkgs,
  nixpkgs-unstable,
  disko,
  impermanence,
  sops-nix,
  microvm,
  nur,
  vscode-extensions,
  cloudns,
  outage-detector,
  nix-topology,
  rhythia,
  callWithInputs,
}:
let
  inherit (builtins) elem;
  inherit (nixpkgs.lib) nixosSystem getName;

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
        nix-topology.nixosModules.default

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
    extraOverlays = [
      (final: prev: {
        obs-studio = prev.obs-studio.override { cudaSupport = true; };
      })
    ];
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

  "homebase-minimal" = makeRPiNixosSystem {
    systemConfiguration = ./raspberrypi/common;
  };

  "homebase" = homebase-minimal.extendModules {
    modules = [
      ./raspberrypi/homebase
      cloudns.nixosModules.default
      outage-detector.nixosModules.default
      sops-nix.nixosModules.default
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

  "nixos-installer" = nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    inherit specialArgs;
    modules = [
      ./nixos-installer
      nix-topology.nixosModules.default
    ];
  };

  "server" = nixpkgs.lib.nixosSystem rec {
    system = "x86_64-linux";
    inherit specialArgs;

    pkgs = import nixpkgs {
      inherit system;

      config = {
        allowUnfreePredicate =
          pkg:
          elem (getName pkg) [
            "nvidia-x11"
            "nvidia-settings"
          ];
      };
    };

    modules = [
      ./server
      disko.nixosModules.default
      microvm.nixosModules.host
      sops-nix.nixosModules.default
      nix-topology.nixosModules.default
    ];
  };
}
