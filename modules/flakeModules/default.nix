{ inputs, self, ... }: {
  imports = [
    inputs.flake-parts.flakeModules.flakeModules
  ];

  flake = {
    flakeModules.default = self.flake.flakeModules.pkgsLib;
  };
}
