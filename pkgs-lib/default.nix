{
  callPackage,
}:
{
  mkAutostart = callPackage ./mkAutostart.nix { };
  writeAmberApplication = callPackage ./writeAmberApplication.nix { };
}
