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

  perSystem = { self', pkgs, ... }: {
    devShells.deploy = self.lib.mkShellWithMeta pkgs {
      packages = with pkgs; [
        deploy-rs
        nixos-anywhere
        wireguard-tools
        magic-wormhole
        sops
        ssh-to-age
        self'.packages.default # just, with the tools its recipes need
      ];
    };
  };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
