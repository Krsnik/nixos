{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.starship =
      { config, ... }:
      {
        programs.starship = {
          enable = true;

          enableBashIntegration = config.programs.bash.enable;
        };
      };
  };
}
