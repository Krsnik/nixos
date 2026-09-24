{ lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { pkgs, ... }: {
    packages.logseq = pkgs.callPackage ./_logseq/desktop.nix { };
    packages.logseq-webapp = pkgs.callPackage ./_logseq/webapp.nix { };
    packages.logseq-sync = pkgs.callPackage ./_logseq/sync.nix { };
    packages.logseq-android = pkgs.callPackage ./_logseq/android.nix { };
  };
}
