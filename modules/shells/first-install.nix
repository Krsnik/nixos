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
    devShells.first-install = self.pkgsLib.${pkgs.stdenv.hostPlatform.system}.mkShellWithMeta {
      packages = with pkgs; [
        disko
      ];
    };
  };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
