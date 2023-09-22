{pkgs, ...}: {
  config = {
    # Hyprland with Nvidia drivers
    hardware = {
      # OpenGL
      opengl.enable = true;
    };

    services.xserver.enable = true;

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
  };
}
