{
  description = "PLACEHOLDER";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      supportedSystems = [ "x86_64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
    in
    {
      packages =
        let
          name = "zig";
          src = ./.;

          makeZigProgram =
            {
              system,
              buildMode,
            }:
            pkgs.${system}.stdenvNoCC.mkDerivation {
              inherit name src;

              nativeBuildInputs = [
                pkgs.${system}.zig
              ];

              buildPhase = ''
                mkdir -p .cache

                ${
                  if builtins.pathExists ./deps.nix then
                    "ln -s ${pkgs.${system}.callPackage ./deps.nix { }} .cache/p"
                  else
                    ""
                }

                zig build -Doptimize=${buildMode} \
                --cache-dir $(pwd)/zig-cache \
                --global-cache-dir $(pwd)/.cache \
                --prefix $out
              '';
            };
        in
        forAllSystems (system: rec {
          release-fast = makeZigProgram {
            inherit system;
            buildMode = "ReleaseFast";
          };
          releaseSafe = makeZigProgram {
            inherit system;
            buildMode = "ReleaseSafe";
          };
          releaseSmall = makeZigProgram {
            inherit system;
            buildMode = "ReleaseSmall";
          };
          debug = makeZigProgram {
            inherit system;
            buildMode = "Debug";
          };

          default = release-fast;
        });

      # # Formatter `nix fmt`
      formatter = forAllSystems (system: pkgs.${system}.alejandra);

      # Dev Shell `nix develop`
      # https://machengine.org/about/nixos-usage/
      devShells = forAllSystems (system: {
        default = pkgs.${system}.mkShellNoCC {
          packages = with pkgs.${system}; [
            zig
            zls
            zon2nix
          ];
        };
      });
    };
}
