{
  inputs,
  self,
  lib,
  ...
}:
{
  imports = [
    inputs.flake-parts.flakeModules.touchup
  ];

  systems = lib.systems.flakeExposed;

  perSystem = { pkgs, ... }: {
    formatter = pkgs.nixfmt-tree;
  };

  touchup.attr.formatter.finish = self.lib.filterBuildableSystems;
}
