{
  flake = {
    nixosModules.nixpkgs = {
      nixpkgs = {
        config = {
          allowUnfree = false;
          allowBroken = false;
        };
      };
    };
  };
}
