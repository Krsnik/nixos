# Every target Logseq builds to. The derivations themselves are ordinary
# callPackage files (./desktop.nix and friends), so they stay usable from a
# plain nixpkgs overlay — this module only wires them into the flake.
{ lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = {
        logseq = pkgs.callPackage ./desktop.nix { };
        logseq-webapp = pkgs.callPackage ./webapp.nix { };
        logseq-sync = pkgs.callPackage ./sync.nix { };
      }
      # The Android build needs the x86_64 SDK binaries; see android.nix.
      // lib.optionalAttrs (system == "x86_64-linux") {
        logseq-android = pkgs.callPackage ./android.nix { };
      };
    };
}
