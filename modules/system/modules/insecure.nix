{ self, ... }: {
  flake = {
    nixosModules.insecure = self.lib.mkInsecureModule;
  };
}
