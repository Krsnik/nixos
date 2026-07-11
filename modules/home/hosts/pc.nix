{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.pc = {
      targets.genericLinux.enable = false;

      dconf.settings = {
        "org/gnome/settings-daemon/plugins/power" = {
          sleep-inactive-ac-type = "nothing"; # Automatic suspend/hibernation creates a suspend/hibernation loop
          power-button-action = "suspend";
        };
      };

      nixpkgs.overlays = [
        self.overlays.obs-studio-with-cuda
      ];

      programs.obs-studio.autostartReplayBuffer = true;

      home.stateVersion = "23.11";
    };
  };
}
