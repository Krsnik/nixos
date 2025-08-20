{
  system,
  disko,
  callPackage,
}:
rec {
  default = deploy;

  first-install = callPackage ./first-install.nix { disko = disko.packages.${system}.default; };
  deploy = callPackage ./deploy.nix { };
  dconf = callPackage ./dconf.nix { };
}
