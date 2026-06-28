{ inputs, ... }: {
  flake = {
    overlays.unstable = final: prev: {
      # https://github.com/nix-community/home-manager/issues/1538#issuecomment-706627100
      unstable = import inputs.nixpkgs-unstable {
        inherit (prev) config;
        inherit (prev.stdenv.hostPlatform) system;
      };
    };
  };
}
