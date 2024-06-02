{pkgs, ...}: {
  hardware.opengl.enable = true;

  # Remove unwanted gnome applications
  environment.gnome.excludePackages =
    (with pkgs; [
      # gnome-photos
      gnome-tour
      gedit # text editor
    ])
    ++ (with pkgs.gnome; [
      # cheese # webcam tool
      gnome-music
      # gnome-terminal
      # eog # image viewer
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
  services.xserver = {
    enable = true;
    desktopManager.gnome.enable = true;

    displayManager = {
      gdm = {
        enable = true;
        wayland = true;
      };
    };
  };

  services.displayManager = {
    defaultSession = "gnome";

    autoLogin = {
      enable = true;
      user = "kristian";
    };
  };

  # Workaround for GNOME crashing (https://github.com/NixOS/nixpkgs/issues/103746)
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;
}
