{ inputs, lib, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkShellWithMeta =
      pkgs:
      args@{
        packages ? [ ],
        nativeBuildInputs ? [ ],
        buildInputs ? [ ],
        ...
      }:
      let
        deps = packages ++ nativeBuildInputs ++ buildInputs;
      in
      (pkgs.mkShellNoCC args).overrideAttrs (old: {
        passthru = (old.passthru or { }) // {
          supportedSystems = builtins.filter (
            system: lib.all (pkg: lib.meta.availableOn (lib.systems.elaborate system) pkg) deps
          ) lib.systems.flakeExposed;
        };
      });
  };
}
