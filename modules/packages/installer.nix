{
  config,
  inputs,
  self,
  lib,
  ...
}:
{
  systems = lib.systems.flakeExposed;

  perSystem = { system, ... }: {
    packages.nixos-installer =
      (inputs.nixpkgs.lib.nixosSystem {
        modules = [
          config.flake.nixosModules.remote-deploy
          ({ modulesPath, pkgs, ... }: {
            imports = [
              "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
            ];

            nixpkgs.hostPlatform = system;

            # Ensure boot logs are visible on serial console and keep VGA as fallback.
            boot.kernelParams = [
              "console=tty0"
              "console=ttyS0,115200n8"
            ];

            # Enable flakes
            nix.settings.experimental-features = [
              "nix-command"
              "flakes"
            ];

            # Mount this flake
            environment.etc."nixos".source = self;

            environment.systemPackages = with pkgs; [
              deploy-rs
            ];
          })
        ];
      }).config.system.build.isoImage;
  };
}
