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

  perSystem =
    {
      self',
      inputs',
      pkgs,
      ...
    }:
    {
      devShells.deploy = self.lib.mkShellWithMeta pkgs {
        packages = with pkgs; [
          nixos-anywhere
          wireguard-tools
          magic-wormhole
          sops
          ssh-to-age
          inputs'.deploy-rs.packages.default # the same build as the activate-rs deployed with each node
          self'.packages.default # just, with the tools its recipes need
        ];
      };
    };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
