{
  self,
  inputs,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
  ];

  # Ensure boot logs are visible on serial console and keep VGA as fallback.
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200n8"
  ];

  # Enable SSH in the boot process.
  systemd.services.sshd.wantedBy = pkgs.lib.mkForce [ "multi-user.target" ];
  users.users."kristian" = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$3iFGtNa/RdsK5p4r7UEJj.$DdNnW/Ol6RXYpHMuPQ2Z/hjyneGpHW5E7HniV.LXOc7"; # TODO: sops
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
    ];
  };

  # Enable flakes
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Mount this flake
  environment.etc."nixos".source = self;

  environment.systemPackages = [
    inputs.disko.packages.${pkgs.stdenv.hostPlatform}.default # add disko-install program
  ];
}
