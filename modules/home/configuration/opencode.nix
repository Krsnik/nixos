{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.opencode = {
      programs.opencode = {
        enable = true;
      };
    };
  };
}
