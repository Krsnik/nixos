# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  pkgs,
  lib,
  ...
}: {
  imports = [
    # Include the results of thehardware scan.
    ./hardware-configuration.nix
  ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Limit the number of generations nixos keeps
  boot.loader.systemd-boot.configurationLimit = 100;

  # For cross-compilations with arm64 machines
  boot.binfmt.emulatedSystems = ["aarch64-linux"];

  # Setup keyfile
  boot.initrd.secrets = {
    "/crypto_keyfile.bin" = null;
  };

  # Enable swap on luks
  boot.initrd.luks.devices."luks-3c01f0b7-cc86-4fb5-9ccc-4f9d398c9c16".device = "/dev/disk/by-uuid/3c01f0b7-cc86-4fb5-9ccc-4f9d398c9c16";
  boot.initrd.luks.devices."luks-3c01f0b7-cc86-4fb5-9ccc-4f9d398c9c16".keyFile = "/crypto_keyfile.bin";

  networking.hostName = "nixos"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
  networking.firewall.enable = true;
  networking.firewall.allowPing = false;

  # Enable networking
  networking.networkmanager.enable = true;

  # Allow Flakes
  nix.settings.experimental-features = ["nix-command" "flakes"];

  # Reduce the space nix takes
  nix.settings.auto-optimise-store = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = false;
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [
      "nvidia-x11"
      "nvidia-settings"
      "steam"
      "steam-original"
      "steam-run"
    ];

  nixpkgs.config.permittedInsecurePackages = [
    "python-2.7.18.6"
  ];

  # System Packages
  environment.systemPackages = with pkgs; [
    git # Flakes use Git to pull dependencies from data sources, so Git must be installed first
    opentabletdriver
  ];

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

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.kristian = {
    isNormalUser = true;
    description = "Kristian";
    extraGroups = ["networkmanager" "wheel" "scanner" "lp"];
    packages = [pkgs.home-manager];
  };

  # Enable automatic login for the user.
  services.getty.autologinUser = "kristian";

  # Syncthing
  services.syncthing = {
    enable = true;
    user = "kristian";
    dataDir = "/home/kristian";
    overrideDevices = true; # overrides any devices added or deleted through the WebUI
    overrideFolders = true; # overrides any folders added or deleted through the WebUI
    folders = {
      Sync = {
        enable = true;
        id = "l3rel-ouprr";
        ignorePerms = false;
        path = "/home/kristian/Sync";
        devices = ["Server" "Phone" "Laptop"];
      };
    };
    devices = {
      Server = {
        id = "JDHNKTX-VMKTMRB-YHN5Y2G-FXHRY5R-GTVGTJK-A2Q3OQB-I4A3KHG-V3UG4A4";
        introducer = true;
        autoAcceptFolders = true;
      };
      Phone = {id = "6YE5XCM-MDEEQKZ-5XIBZX5-ZKLLDH2-B4MCVWG-2ICPJXV-HD5TGD7-SFGKTQN";};
      Laptop = {id = "5F3Q572-TMXEXU6-NO3VUXJ-AJ6466I-ZFSQHKJ-UBB6GLF-T5CDHY7-U7R2VQT";};
    };
  };

  # Steam
  programs.steam = {
    enable = true;
    #  remotePlay.openFirewall = false; # Open ports in the firewall for Steam Remote Play
    #  dedicatedServer.openFirewall = false; # Open ports in the firewall for Source Dedicated Server
  };

  # Printing
  services.printing.enable = true;
  services.avahi.enable = true;
  services.avahi.nssmdns = true;
  # for a WiFi printer
  services.avahi.openFirewall = true;

  # Scanning
  hardware.sane.enable = true;
  hardware.sane.extraBackends = [pkgs.sane-airscan];

  # Hyprland with Nvidia drivers
  hardware = {
    # OpenGL
    opengl.enable = true;

    # Most wayland compositors need this
    nvidia.modesetting.enable = true;

    # Fix graphical corruption on suspend/resume
    # https://nixos.wiki/wiki/Nvidia#Fix_graphical_corruption_on_suspend.2Fresume
    nvidia.powerManagement.enable = true;
  };

  services.xserver.enable = true;
  services.xserver.videoDrivers = ["nvidia"];

  # Desktop Environment
  services.xserver.desktopManager.gnome.enable = true;
  # Remove unwanted gnome applications
  environment.gnome.excludePackages =
    (with pkgs; [
      # gnome-photos
      gnome-tour
    ])
    ++ (with pkgs.gnome; [
      # cheese # webcam tool
      gnome-music
      # gnome-terminal
      gedit # text editor
      epiphany # web browser
      geary # email reader
      # evince # document viewer
      gnome-characters
      totem # video player
      tali # poker game
      iagno # go game
      hitori # sudoku game
      atomix # puzzle game
    ]);
  # Display Manager and login
  services.xserver.displayManager = {
    defaultSession = "gnome";
    gdm = {
      enable = true;
      wayland = true;
    };
    autoLogin = {
      enable = true;
      user = "kristian";
    };
  };

  # Workaround for GNOME crashing (https://github.com/NixOS/nixpkgs/issues/103746)
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.05"; # Did you read the comment?
}
