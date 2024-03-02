{
  description = "A flake template for a Zig program.";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    zig-overlay.url = "github:mitchellh/zig-overlay";
  };

  outputs = {
    self,
    nixpkgs,
    zig-overlay,
  }: let
    supportedSystems = ["x86_64-linux"];
    forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
    zig = forAllSystems (system: zig-overlay.packages.${system}.default); # latest stable zig
  in {
    packages = let
      name = "main";
      src = ./.;

      makeZigProgram = {
        system,
        buildMode,
      }:
        pkgs.${system}.stdenvNoCC.mkDerivation {
          inherit name src;

          nativeBuildInputs = [
            zig.${system}
          ];

          buildPhase = ''
            mkdir -p .cache

            ${
              if builtins.pathExists ./deps.nix
              then "ln -s ${pkgs.${system}.callPackage ./deps.nix {}} .cache/p"
              else ""
            }

            zig build -Doptimize=${buildMode} \
            --cache-dir $(pwd)/zig-cache \
            --global-cache-dir $(pwd)/.cache \
            --prefix $out
          '';
        };
    in
      forAllSystems (
        system: rec {
          release-fast = makeZigProgram {
            inherit system;
            buildMode = "ReleaseFast";
          };
          release-safe = makeZigProgram {
            inherit system;
            buildMode = "ReleaseSafe";
          };
          release-small = makeZigProgram {
            inherit system;
            buildMode = "ReleaseSmall";
          };
          debug = makeZigProgram {
            inherit system;
            buildMode = "Debug";
          };

          default = release-fast;
        }
      );

    # # Formatter `nix fmt`
    formatter = forAllSystems (system: pkgs.${system}.alejandra);

    # Dev Shell `nix develop`
    # https://machengine.org/about/nixos-usage/
    devShells = forAllSystems (system: {
      default = pkgs.${system}.mkShellNoCC {
        packages = with pkgs.${system};
          [
            zls
            zon2nix
          ]
          ++ [zig.${system}];
      };
    });
  };
}
