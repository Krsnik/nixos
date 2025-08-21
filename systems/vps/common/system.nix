{ pkgs, lib, ... }:
let
  inherit (lib) mkDefault;
in
{
  networking = {
    hostName = "vps";
    firewall = {
      enable = true;
      allowPing = false;
    };
  };

  environment.systemPackages = with pkgs; [
    git
    magic-wormhole
  ];

  nix.settings = {
    experimental-features = mkDefault "nix-command flakes";
    auto-optimise-store = true;
    trusted-users = [
      "root"
      "@wheel"
    ];
  };

  security.sudo = {
    enable = true;
    execWheelOnly = true;
    wheelNeedsPassword = false; # So we don't have to set a password for our user
  };

  users = {
    mutableUsers = false; # Disallow creation of new users and groups

    users."kristian" = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
      ];
    };
  };

  time.timeZone = "Europe/Vienna";

  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "de_AT.UTF-8";
    LC_IDENTIFICATION = "de_AT.UTF-8";
    LC_MEASUREMENT = "de_AT.UTF-8";
    LC_MONETARY = "de_AT.UTF-8";
    LC_NAME = "de_AT.UTF-8";
    LC_NUMERIC = "de_AT.UTF-8";
    LC_PAPER = "de_AT.UTF-8";
    LC_TELEPHONE = "de_AT.UTF-8";
    LC_TIME = "de_AT.UTF-8";
  };

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false; # require public key authentication for better security
    settings.PermitRootLogin = "prohibit-password";
  };

  services.fail2ban = {
    enable = true;
  };

  # Open ports for SSH
  networking.firewall.allowedTCPPorts = [ 22 ];
  networking.firewall.allowedUDPPorts = [ 22 ];
}
