{ inputs, ... }: {
  flake = {
    nixosModules.nixpkgs = {
      nixpkgs = {
        config = {
          allowUnfree = false;
          allowBroken = false;
        };

        # nginx security fixes land in -small days before the regular channel.
        # TODO: remove this overlay and the nixpkgs-small input once nixpkgs has nginx >= 1.30.7 (stable) / 1.31.9 (mainline).
        # Fixes CVE-2026-123007, CVE-2026-118899, CVE-2026-123634, CVE-2026-121810, CVE-2026-123633.
        overlays = [
          (final: prev: {
            inherit (inputs.nixpkgs-small.legacyPackages.${prev.stdenv.hostPlatform.system})
              nginx
              nginxMainline
              nginxStable
              ;
          })
        ];
      };
    };
  };
}
