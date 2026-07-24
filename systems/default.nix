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

  "mailserver" = makeVPSNixosSystem {
    systemConfiguration = ./vps/mailserver;
    extraModules = [ inputs.mailserver.nixosModule ];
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
