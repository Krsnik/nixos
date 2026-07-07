{ inputs, lib, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.filterBuildableSystems = lib.filterAttrs (
      system: pkg: lib.meta.availableOn (lib.systems.elaborate system) pkg
    );
  };
}
