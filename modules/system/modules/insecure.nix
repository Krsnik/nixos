{ self, ... }: {
  flake = {
    nixosModules.insecure = self.modules.generic.insecure;
  };
}
