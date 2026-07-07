{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.unfree = self.lib.mkUnfreeModule;
  };
}
