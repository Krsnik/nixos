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

  perSystem = { pkgs, ... }: {
    devShells.dconf = self.lib.mkShellWithMeta pkgs {
      packages = with pkgs; [
        dconf2nix
      ];
    };
  };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
