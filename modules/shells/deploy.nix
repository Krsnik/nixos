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
    devShells.deploy = self.pkgsLib.${pkgs.stdenv.hostPlatform.system}.mkShellWithMeta {
      packages = with pkgs; [
        deploy-rs
        wireguard-tools
        magic-wormhole
        sops
        ssh-to-age
        just
        nix-output-monitor
      ];
    };
  };

  touchup.attr.devShells.any = self.lib.filterShellBySupportedSystems;
}
