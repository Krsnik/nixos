{
  description = "A Typst project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    typst-nix = {
      url = "github:Krsnik/typst-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      typst-nix,
      ...
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "x86_64-darwin"
        "aarch64-linux"
        "aarch64-darwin"
        "i686-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgs = forAllSystems (system: inputs.nixpkgs.legacyPackages.${system});
      typst = forAllSystems (system: typst-nix.lib.${system});

      projects = forAllSystems (system: {
        default = typst.${system}.mkProject {
          src = ./src;
          watchPath = "./src";
          name = "main";
        };
      });
    in
    {
      packages = forAllSystems (system: {
        default = projects.${system}.default.build;
      });

      apps = forAllSystems (system: {
        default = projects.${system}.default.watch { open = true; };
      });

      devShells = forAllSystems (system: {
        default = projects.${system}.default.shell;
      });
    };
}
