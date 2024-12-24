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
      default = pkgs.${system}.python3Packages.buildPythonPackage {
        pname = "main";
        version = "0.1.0";
        src = ./.;

        pyproject = true;

        build-system = with pkgs.${system}.python3Packages; [
          setuptools
        ];

        dependencies = with pkgs.${system}.python3Packages; [];

        optional-dependencies = with pkgs.${system}.python3Packages; {
          dev = [pytest];
        };

        nativeCheckInputs = with pkgs.${system}.python3Packages; [
          pytest
        ];

        checkPhase = ''
          python -m pytest
        '';
      };
    });

    # `nix fmt`
    formatter = forAllSystems (system: pkgs.${system}.alejandra);

    # `nix develop`
    devShells = forAllSystems (system: {
      default = let
        pythonEnv =
          pkgs.${system}.python3.withPackages (ps:
            with ps; [pytest]);
      in
        pkgs.${system}.mkShell {
          packages = [
            pythonEnv
          ];

          shellHook = ''
            if [ ! -d .venv/ ]; then
              echo "Creating Virtual Environment..."
              python -m venv .venv
            fi

            alias activate='source .venv/bin/activate'

            echo "Entering Virtual Environment..."
            source .venv/bin/activate
          '';
        };
    });
  };
}
