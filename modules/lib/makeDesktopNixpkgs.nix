{ inputs, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.makeNixpkgs =
      {
        system,
        extraOverlays ? [ ],
        extraAllowUnfreePredicate ? (_: false),
      }:
      import inputs.nixpkgs {
        inherit system;

        overlays = [
          inputs.nur.overlays.default
          inputs.vscode-extensions.overlays.default
        ]
        ++ extraOverlays;

        config = {
          allowUnfree = true;
        };
      };
  };
}
