{
  flake = {
    # The ChromeOS top row sends plain F1-F10 (and F13 for lock).
    # Map it to its printed functions; Search (meta) + top row gives the F-keys.
    nixosModules.c13-keyboard = {
      services.keyd = {
        enable = true;

        keyboards.internal = {
          ids = [ "0001:0001" ]; # AT Translated Set 2 keyboard (internal only)

          settings = {
            main = {
              f1 = "back";
              f2 = "forward";
              f3 = "f5"; # refresh
              f4 = "f11"; # fullscreen
              f5 = "S-print"; # overview key: instant full-screen screenshot (GNOME's Shift+Print)
              f6 = "brightnessdown";
              f7 = "brightnessup";
              f8 = "mute";
              f9 = "volumedown";
              f10 = "volumeup";
              f13 = "M-l"; # lock screen (GNOME's Super+L)
            };

            # Bindings in a modifier layer are sent without that modifier.
            shift = {
              f5 = "print"; # screenshot UI (selection)
              f6 = "kbdillumdown";
              f7 = "kbdillumup";
              f8 = "micmute";
              # No keycode exists for mic volume: send spare keys (XF86Launch5/6), bound to wpctl in the c13 home module.
              f9 = "f14";
              f10 = "f15";
            };

            meta = {
              f1 = "f1";
              f2 = "f2";
              f3 = "f3";
              f4 = "f4";
              f5 = "f5";
              f6 = "f6";
              f7 = "f7";
              f8 = "f8";
              f9 = "f9";
              f10 = "f10";

              # The keyboard has no page or home/end keys (ChromeOS uses Search + arrows).
              up = "pageup";
              down = "pagedown";
              left = "home";
              right = "end";
            };
          };
        };
      };
    };
  };
}
