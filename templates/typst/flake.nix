{
  description = "PLACEHOLDER";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    supportedSystems = ["x86_64-linux" "x86_64-darwin" "aarch64-linux" "aarch64-darwin"];
    forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
  in {
    # `nix build`
    packages = forAllSystems (system: {
      default = let
        # The main package repository
        previewPackages = pkgs.${system}.fetchFromGitHub {
          owner = "typst";
          repo = "packages";
          rev = "0a5370faafd3b0662310255c4f827f9f2f1425cb";
          sha256 = "J7dJnrTzBzj0DI9Y3G7RNAtgPdp6AmbQo5AhAw79L2U=";
        };

        # Additional packages from different sources
        extraPackages = [
          # rec {
          #   namespace = "local";
          #   name = "myPackage";
          #   version = "0.1.0";
          #   src = ./src/packages/${namespace}/${name}/${version};
          # }
        ];

        lists = pkgs.${system}.lib.lists;
        strings = pkgs.${system}.lib.strings;
      in
        pkgs.${system}.stdenvNoCC.mkDerivation {
          name = "main";
          src = ./src;

          nativeBuildInputs = with pkgs.${system}; [
            typst
          ];

          # Add the main package repository to the local cache as well extra packages from different sources.
          # Collitions result in build error.
          # This is done as Typst cannot access the internet in the sandbox.
          configurePhase = ''
            HOME=$(pwd)

            mkdir -p $HOME/.cache/typst
            cp -r --no-preserve mode ${previewPackages}/packages $HOME/.cache/typst

            ${strings.concatStringsSep "\n" (lists.forEach extraPackages (
              {
                namespace,
                name,
                version,
                src,
              }: ''
                mkdir -p $HOME/.cache/typst/packages/${namespace}/${name}
                ln -s ${src} $HOME/.cache/typst/packages/${namespace}/${name}/${version}
              ''
            ))}
          '';

          buildPhase = ''
            typst compile $src/main.typ out.pdf
          '';

          installPhase = ''
            install -m 444 out.pdf $out
          '';
        };
    });

    # `nix fmt`
    formatter = forAllSystems (system: pkgs.${system}.alejandra);

    # `nix develop`
    devShells = forAllSystems (system: {
      default = pkgs.${system}.mkShellNoCC {
        packages = with pkgs.${system}; [
          typst
        ];
      };
    });
  };
}
