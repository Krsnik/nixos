{
  inputs,
  flake-parts-lib,
  lib,
  ...
}:
let
  inherit (lib) mkOption;
  inherit (lib.types) lazyAttrsOf raw;
  inherit (flake-parts-lib) mkTransposedPerSystemModule;
in
rec {
  imports = [
    inputs.flake-parts.flakeModules.flakeModules
    flake.flakeModules.pkgsLib
  ];

  flake = {
    flakeModules.pkgsLib = mkTransposedPerSystemModule {
      name = "pkgsLib";
      option = mkOption {
        type = lazyAttrsOf raw;
        default = { };
        description = ''
          Package-dependent helper functions for the current system.

          Allows defining `flake.pkgsLib.<system>` in multiple flake-parts modules.
        '';
      };
      file = ./pkgsLib.nix;
    };
  };
}
