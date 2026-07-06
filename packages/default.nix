{
  self,
  system,
  callPackage,
}:
{
  marked = (callPackage ./marked { })."marked-16.1.2";

  nixos-installer = self.nixosConfigurations.nixos-installer.config.system.build.isoImage;
}
