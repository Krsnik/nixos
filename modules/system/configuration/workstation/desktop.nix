{
  flake = {
    nixosModules.desktop = { pkgs, ... }: {
      hardware.graphics.enable = true;

      # Remove unwanted gnome applications
      environment.gnome.excludePackages = with pkgs; [
        gnome-tour
        gnome-photos
        gedit # text editor
        gnome-music
        epiphany # web browser
        geary # email reader
        gnome-characters
        totem # video player
        tali # dice game
        iagno # reversi game
        hitori # logic puzzle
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

      # gpg-agent is the SSH agent (homeModules.gpg); GNOME's own would take over SSH_AUTH_SOCK.
      services.gnome.gcr-ssh-agent.enable = false;
    };
  };
}
