{ self, ... }: {
  flake = {
    nixosModules.unfree = self.modules.generic.unfree;
  };
}
