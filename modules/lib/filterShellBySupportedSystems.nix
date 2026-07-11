{
  inputs,
  config,
  lib,
  ...
}:
{
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.filterShellBySupportedSystems = system: {
      any = shell: {
        enable =
          lib.elem system.attrName
            config.flake.devShells.${system.attrName}.${shell.attrName}.passthru.supportedSystems;
      };
    };
  };
}
