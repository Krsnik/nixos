{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.t490 = {
      targets.genericLinux.enable = false;

      dconf.settings = {
        "org/gnome/settings-daemon/plugins/power" = {
          sleep-inactive-ac-type = "suspend";
          power-button-action = "hibernate";
        };
      };

      home.stateVersion = "26.05";
    };
  };
}
