{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.podman = {
      services.podman.enable = true;
    };
  };
}
