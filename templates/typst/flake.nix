{
  description = "Placeholder";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    typst-nix = {
      url = "git+https://git.krsnik.at/kristian/typst-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-develop-gha = {
      url = "git+http://git.krsnik.at/github/nix-develop";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      typst-nix,
      nix-develop-gha,
      ...
    }:
    let
      inherit (nixpkgs.lib) genAttrs;

      supportedSystems = [
        "x86_64-linux"
        "x86_64-darwin"
        "aarch64-linux"
        "aarch64-darwin"
        "i686-linux"
      ];
      forAllSystems = genAttrs supportedSystems;
      pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
      typst = forAllSystems (system: typst-nix.lib.${system});

      project = forAllSystems (
        system:
        typst.${system}.mkTypstProject {
          src = ./src;
          name = "placeholder";
        }
      );
    in
    {
      packages = forAllSystems (system: {
        default = project.${system}.build;

        workflow = nix-develop-gha.packages.${system}.default;
      });

      apps = forAllSystems (system: {
        default = project.${system}.watch { open = true; };
      });

      devShells = forAllSystems (system: {
        default = project.${system}.shell;

        workflow = pkgs.${system}.mkShellNoCC {
          packages = with pkgs.${system}; [
            nodejs # Needed by: Checkout Action
            jq # Needed by: Release Action
            dpkg # Needed by: Release Action
          ];
        };
      });
    };
}
