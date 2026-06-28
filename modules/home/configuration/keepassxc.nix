{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.keepassxc = {
      programs.keepassxc = {
        enable = true;

        autostart = true;
      };
    };
  };
}
