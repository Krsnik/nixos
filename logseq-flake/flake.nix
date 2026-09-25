{
  description = "Logseq for Linux: desktop client, web app, sync server and Android app";

  # nixpkgs is the only input by design: everything here is a plain
  # callPackage-able derivation, so this flake stays liftable into its own
  # repository without dragging the surrounding NixOS configuration along.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    { self, nixpkgs }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          logseq = pkgs.callPackage ./desktop.nix { };
          logseq-webapp = pkgs.callPackage ./webapp.nix { };
          logseq-sync = pkgs.callPackage ./sync.nix { };
        }
        # The Android build needs the x86_64 SDK binaries; see android.nix.
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          logseq-android = pkgs.callPackage ./android.nix { };
        }
      );

      # Plain import, not callPackage: nixpkgs has its own `logseq` attribute
      # and callPackage would silently inject it for an argument of that name.
      checks = forAllSystems (
        system:
        import ./tests.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          packages = self.packages.${system};
        }
      );
    };
}
