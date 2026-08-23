{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.c13 = {
      targets.genericLinux.enable = false;

      dconf.settings = {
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
