{
  inputs,
  flake-parts-lib,
  lib,
  ...
}:
rec {
  imports = [
    inputs.flake-parts.flakeModules.flakeModules
    flake.flakeModules.deploy
  ];

  flake = {
    flakeModules.deploy = flake-parts-lib.mkTransposedPerSystemModule {
      name = "deploy";
      option = lib.mkOption {
        type = lib.types.lazyAttrsOf lib.types.raw;
        default = { };
        description = ''
          Package-dependent helper functions for the current system.

          Allows defining `flake.deploy.<name>` in multiple flake-parts modules.
        '';
      };
      file = __curPos.file;
    };
  };
}
