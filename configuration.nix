# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, lib, ... }:
{
  imports =
    [ # Include the results of thehardware scan.
      ./hardware-configuration.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Limit the number of generations nixos keeps
  boot.loader.systemd-boot.configurationLimit = 100;

  # For cross-compilations with arm64 machines
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  # Setup keyfile
  boot.initrd.secrets = {
    "/crypto_keyfile.bin" = null;
  };

  # Enable swap on luks
  boot.initrd.luks.devices."luks-417186ba-db11-44e1-a2af-54c529731359".device = "/dev/disk/by-uuid/417186ba-db11-44e1-a2af-54c529731359";
  boot.initrd.luks.devices."luks-417186ba-db11-44e1-a2af-54c529731359".keyFile = "/crypto_keyfile.bin";

  networking.hostName = "nixos"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
  networking.firewall.enable = true;
  networking.firewall.allowPing = false;

  # Enable networking
  networking.networkmanager.enable = true;

  # Allow Flakes
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # Reduce the space nix takes
  nix.settings.auto-optimise-store = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = false;
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [
    "nvidia-x11" "nvidia-settings"
  ];

  # Printing
  services.printing.enable = true;
  services.avahi.enable = true;
  services.avahi.nssmdns = true;
  # for a WiFi printer
  services.avahi.openFirewall = true;

  # System Packages
  environment.systemPackages = with pkgs; [
    git # Flakes use Git to pull dependencies from data sources, so Git must be installed first
    #sshfs
  ];

  environment.sessionVariables = {
    # If your cursor becomes invisible
    WLR_NO_HARDWARE_CURSORS = "1";
    # Optional, hint electron apps to use wayland:
    NIXOS_OZONE_WL = "1";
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

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.kristian = {
    isNormalUser = true;
    description = "Kristian";
    extraGroups = [ "networkmanager" "wheel" ];
    packages = [ pkgs.home-manager ];
  };


  # Enable automatic login for the user.
  services.getty.autologinUser = "kristian";


  # SSHFS
  system.fsPackages = [ pkgs.sshfs ];
  #fileSystems."/mnt/Media" = {
  #  device = "kristian@krsnik.at:/mnt/TITAN/Media";
  #  fsType = "sshfs";
  #  options = [
  #    # Filesystem options
  #    "allow_other"         # for non-root access
  #    "_netdev"             # this is a network fs
  #    "x-systemd.automount" # mount on demand
#
#      # SSH options
#      "reconnect"              # handle connection drops
#      "ServerAliveInterval=15" # keep connections alive
#      "IdentityFile=/home/kristian/.ssh/id_ed25519"
#      #"idmap=1000" # id of user kristian
#    ];
#  };
#  fileSystems."/mnt/Documents" = {
#    device = "kristian@krsnik.at:/mnt/TITAN/Documents";
#    fsType = "sshfs";
#    options = [
#      # Filesystem options
#      "allow_other"         # for non-root access
#      "_netdev"             # this is a network fs
#      "x-systemd.automount" # mount on demand
#
#      # SSH options
#      "reconnect"              # handle connection drops
#      "ServerAliveInterval=15" # keep connections alive
#      "IdentityFile=/home/kristian/.ssh/id_ed25519"
#      #"idmap=1000" # id of user kristian
#    ];
#  };

  # Syncthing
  services.syncthing = {
    enable = true;
    user = "kristian";
    dataDir = "/home/kristian";
    overrideDevices = true; # overrides any devices added or deleted through the WebUI
    overrideFolders = true; # overrides any folders added or deleted through the WebUI
    folders= {
      Sync = {
        enable = true;
	id = "l3rel-ouprr";
	ignorePerms = false;
        path = "/home/kristian/Sync";
	devices = [ "Server" "Phone" "Laptop" ];
      };
    };
    devices = {
      Server = {
        id = "JDHNKTX-VMKTMRB-YHN5Y2G-FXHRY5R-GTVGTJK-A2Q3OQB-I4A3KHG-V3UG4A4";
	introducer = true;
	autoAcceptFolders = true;
      };
      Phone  = { id = "6YE5XCM-MDEEQKZ-5XIBZX5-ZKLLDH2-B4MCVWG-2ICPJXV-HD5TGD7-SFGKTQN"; };
      Laptop = { id = "5F3Q572-TMXEXU6-NO3VUXJ-AJ6466I-ZFSQHKJ-UBB6GLF-T5CDHY7-U7R2VQT"; };
    };
  };

  # Steam
  #programs.steam = {
  #  enable = true;
  #  remotePlay.openFirewall = false; # Open ports in the firewall for Steam Remote Play
  #  dedicatedServer.openFirewall = false; # Open ports in the firewall for Source Dedicated Server
  #};

  # For swaylock in home manager
  security.polkit.enable = true;

  # Sound (Pipewire)
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # Bluetooth
  hardware.bluetooth.enable = true;

  # Hyprland with Nvidia drivers
  hardware = {
    # OpenGL
    opengl.enable = true;

    # Most wayland compositors need this
    nvidia.modesetting.enable = true;
  };

  services.xserver.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  services.xserver.displayManager.gdm = {
    enable = true;
    wayland = true;
  };

  services.xserver.displayManager.autoLogin = {
    enable = true;
    user = "kristian";
  };

  # Hyprland
  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
    nvidiaPatches = true;
  };

  # Desktop Portals
  xdg.portal.enable = true;
  xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-hyprland ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.05"; # Did you read the comment?
}
