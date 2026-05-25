{
  self,
  pkgs,
  ...
}:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports = (getModulesInDir { dir = ./.; });

  # Enable SSH in the boot process.
  systemd.services.sshd.wantedBy = pkgs.lib.mkForce [ "multi-user.target" ];
  users.users."kristian" = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$3iFGtNa/RdsK5p4r7UEJj.$DdNnW/Ol6RXYpHMuPQ2Z/hjyneGpHW5E7HniV.LXOc7";
    extraGroups = [
      "wheel"
      "keys"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
    ];
  };

  security.sudo = {
    enable = true;
    execWheelOnly = true;
    wheelNeedsPassword = false; # So we don't have to set a password for our user
  };

  # Extra configuration
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = true;
    trusted-users = [
      "root"
      "@wheel"
    ];
  };

  boot = {
    loader = {
      # TrueNAS/bhyve VMs can lose EFI NVRAM entries; avoid depending on them.
      efi.canTouchEfiVariables = false;

      systemd-boot = {
        enable = true;

        # Limit the number of generations nixos should keep
        configurationLimit = 100;
      };
    };

    initrd.systemd.enable = true;
  };

  # Ensure boot logs are visible on serial console and keep VGA as fallback.
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200n8"
  ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false; # require public key authentication for better security
    settings.PermitRootLogin = "prohibit-password";
  };

  # Improve hypervisor <-> guest lifecycle signaling (shutdown/reboot state)
  # so VM managers can detect a graceful guest shutdown reliably.
  services.qemuGuest.enable = true;
  systemd.services.qemu-guest-agent.wantedBy = [ "multi-user.target" ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It`s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?
}
