{ ... }:
{
  services = {
    xserver = {
      enable = true;
      displayManager.lightdm.enable = true;
      # videoDrivers = ["fbdev"];
    };

    desktopManager.gnome.enable = true;
  };
  #   # Display Manager and login
  #   services.xserver = {
  #     enable = true;

  #     # Configure keymap in X11
  #     layout = "at";
  #     xkbVariant = "nodeadkeys";

  #     desktopManager.gnome.enable = true;

  #     displayManager = {
  #       defaultSession = "gnome";

  #       lightdm = {
  #         enable = true;
  #         # wayland = true;
  #       };

  #       autoLogin = {
  #         enable = true;
  #         user = "gabriele";
  #       };
  #     };
  #   };

  #   # Workaround for GNOME crashing (https://github.com/NixOS/nixpkgs/issues/103746)
  #   systemd.services."getty@tty1".enable = false;
  #   systemd.services."autovt@tty1".enable = false;
}
