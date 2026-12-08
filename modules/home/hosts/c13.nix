{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.c13 = { pkgs, ... }: {
      dconf.settings = {
        # Shift + volume keys on the top row (see nixosModules.c13-keyboard).
        "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/mic-volume-down" = {
          binding = "XF86Launch5";
          command = "${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%-";
          name = "Microphone volume down";
        };

        "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/mic-volume-up" = {
          binding = "XF86Launch6";
          command = "${pkgs.wireplumber}/bin/wpctl set-volume --limit 1.0 @DEFAULT_AUDIO_SOURCE@ 5%+";
          name = "Microphone volume up";
        };

        "org/gnome/settings-daemon/plugins/power" = {
          sleep-inactive-battery-type = "nothing";
          sleep-inactive-ac-type = "nothing";
          power-button-action = "nothing";
        };
      };

      home.stateVersion = "26.05";
    };
  };
}
