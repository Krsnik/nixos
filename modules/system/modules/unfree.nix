{ self, ... }: {
  flake = {
    nixosModules.unfree = self.lib.mkUnfreeModule;
  };
}
