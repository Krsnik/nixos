{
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
          ({ modulesPath, ... }: {
            imports = [
              "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
            ];

            nixpkgs.hostPlatform = system;

            users.users.root.openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
            ];
            services.openssh.settings.PasswordAuthentication = false;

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
          })
        ];
      }).config.system.build.isoImage;
  };
}
