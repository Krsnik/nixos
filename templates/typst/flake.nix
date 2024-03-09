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
        previewPackages =
          pkgs.${system}.fetchFromGitHub
          {
            owner = "typst";
            repo = "packages";
            rev = "0a5370faafd3b0662310255c4f827f9f2f1425cb";
            sha256 = "J7dJnrTzBzj0DI9Y3G7RNAtgPdp6AmbQo5AhAw79L2U=";
          };

        packages = [
          rec {
            namespace = "preview";
            name = "polylux";
            version = "0.3.1";
            src = "${previewPackages}/packages/${namespace}/${name}/${version}";
          }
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

          # Add packages to the local cache as typst cannot download them in the sandbox.
          configurePhase = ''
            HOME=$(pwd)

            ${strings.concatStringsSep "\n" (lists.forEach packages (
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
