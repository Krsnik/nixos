{
  flake = {
    homeModules.nixpkgs = {
      nixpkgs = {
        config = {
          allowUnfree = false;
          allowBroken = false;
        };
      };
    };
  };
}
