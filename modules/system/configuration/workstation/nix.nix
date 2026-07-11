{ self, inputs, ... }:
{
  flake = {
    nixosModules.nix = {
      nix = {
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];

          # Reduce the space the nix store takes up
          auto-optimise-store = true;
        };

        # automatic garbage collection
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 30d";
        };

        registry = {
          "self".flake = self;
          "stable".flake = inputs.nixpkgs;
          "unstable".flake = inputs.nixpkgs-unstable;
        };
      };
    };
  };
}
