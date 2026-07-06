{
  flake = {
    nixosModules.desktop =
      { pkgs, ... }:
      {
        hardware.graphics.enable = true;

        # Remove unwanted gnome applications
        environment.gnome.excludePackages = with pkgs; [
          gnome-tour
          gnome-photos
          gedit # text editor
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
        ];

        # Display Manager and login
        services.desktopManager.gnome.enable = true;

        services.displayManager = {
          defaultSession = "gnome";

          gdm = {
            enable = true;
          };

          autoLogin = {
            enable = false;
            user = "kristian";
          };
        };

        # Workaround for GNOME crashing (https://github.com/NixOS/nixpkgs/issues/103746)
        systemd.services."getty@tty1".enable = false;
        systemd.services."autovt@tty1".enable = false;
      };
  };
}
