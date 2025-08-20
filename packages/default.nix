{
  self,
  system,
  callPackage,
}:
{
  marked = (callPackage ./marked { })."marked-16.1.2";

  pdf-threshold = callPackage ./pdf-threshold/package.nix {
    inherit (self.pkgs-lib.${system}) writeAmberApplication;
  };
}
