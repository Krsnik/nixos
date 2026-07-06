{
  inputs,
  flake-parts-lib,
  lib,
  ...
}:
rec {
  imports = [
    inputs.flake-parts.flakeModules.flakeModules
    flake.flakeModules.pkgsLib
  ];

  flake = {
    flakeModules.pkgsLib = flake-parts-lib.mkTransposedPerSystemModule {
      name = "pkgsLib";
      option = lib.mkOption {
        type = lib.types.lazyAttrsOf lib.types.raw;
        default = { };
        description = ''
          Package-dependent helper functions for the current system.

          Allows defining `flake.pkgsLib.<system>` in multiple flake-parts modules.
        '';
      };
      file = __curPos.file;
    };
  };
}
