{
  pkgs,
  lib ? pkgs.lib,
  pkgs-lib ? import ../pkgs-lib { inherit pkgs; },
}:
let
  inherit (pkgs) callPackage;
in
{
  marked = (callPackage ./marked { })."marked-16.1.2";

  pdf-threshold = callPackage ./pdf-threshold/package.nix {
    inherit (pkgs-lib) writeAmberApplication;
  };
}
