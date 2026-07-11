{
  inputs,
  lib,
  self,
  ...
}:
{
  imports = [
    inputs.flake-parts.flakeModules.touchup
  ];

  systems = lib.systems.flakeExposed;

  perSystem = { config, ... }: {
    devShells.default = config.devShells.deploy;
  };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
