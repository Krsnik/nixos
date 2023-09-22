# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running `nixos-help`).
{pkgs, ...}: {
  imports = [
    ./audio.nix
    ./desktop.nix
    ./packages.nix
    ./printing.nix
    ./syncthing.nix
    ./virtualisation.nix
  ];

  config = {
    boot = {
      loader = {
        efi.canTouchEfiVariables = true;

        systemd-boot = {
          enable = true;

          # Limit the number of generations nixos should keep
          configurationLimit = 100;
        };
      };
    };

    networking = {
      hostName = "nixos"; # Define your hostname.

      # Enable networking
      networkmanager.enable = true;
      # wireless.enable = true;  # Enables wireless support via wpa_supplicant.

      firewall.enable = true;
      firewall.allowPing = false;
    };

    # Allow Flakes
    nix.settings = {
      experimental-features = ["nix-command" "flakes"];

      # Reduce the space nix takes
      auto-optimise-store = true;
    };

    # Set your time zone.
    time.timeZone = "Europe/Vienna";

    # Select internationalisation properties.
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

    # Configure console keyboard layout
    console.keyMap = "de";

    # Configure keymap in X11
    services.xserver = {
      layout = "at";
      xkbVariant = "nodeadkeys";
    };

    # Define a user account. Don't forget to set a password with `passwd`.
    users.users.kristian = {
      isNormalUser = true;
      description = "Kristian";
      extraGroups = ["networkmanager" "wheel"];
      packages = [pkgs.home-manager];
    };

    # Enable automatic login for the user.
    services.getty.autologinUser = "kristian";

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It`s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "23.05"; # Did you read the comment?
  };
}
