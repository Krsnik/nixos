{ lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { pkgs, ... }: {
    packages.logseq = pkgs.callPackage ./_logseq/desktop.nix { };
  };
}
