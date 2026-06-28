{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.direnv =
      { config, ... }:
      {
        programs.direnv = {
          enable = true;

          nix-direnv.enable = true;
          enableBashIntegration = config.programs.bash.enable;
        };
      };
  };
}
