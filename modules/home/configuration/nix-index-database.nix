{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.nix-index-database = {
      imports = [
        inputs.nix-index-database.homeModules.default
      ];

      programs.nix-index-database.comma = {
        enable = true;
      };
    };
  };
}
