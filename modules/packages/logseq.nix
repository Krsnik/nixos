{ lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { pkgs, ... }: {
    packages.logseq = pkgs.callPackage ./_logseq/linux.nix (
      removeAttrs (pkgs.callPackage ./_logseq/common.nix { }) [
        "override"
        "overrideDerivation"
      ]
    );
  };
}
