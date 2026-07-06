{ self, inputs, ... }:
{
  flake = {
    nixosModules.nix = {
      nix.registry = {
        "self".flake = self;
        "stable".flake = inputs.nixpkgs;
        "unstable".flake = inputs.nixpkgs-unstable;
      };
    };
  };
}
