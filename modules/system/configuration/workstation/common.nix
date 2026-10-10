{
  flake = {
    nixosModules.common = { pkgs, ... }: {
      networking = {
        networkmanager.enable = true;
        firewall.enable = true;
        firewall.allowPing = false;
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

      # Input sources themselves are set via dconf in homeModules.gnome.
      i18n.inputMethod = {
        enable = true;
        type = "ibus";
        ibus.engines = with pkgs.ibus-engines; [ mozc ]; # japanese
      };

      # Configure console keyboard layout
      console.keyMap = "de";

      # Configure keymap in X11
      services.xserver.xkb = {
        layout = "at";
        variant = "nodeadkeys";
      };
    };
  };
}
