{ self, nixpkgs }:
{
  homebase-minimal =
    (self.nixosConfigurations.homebase-minimal.extendModules {
      modules = [ "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix" ];
    }).config.system.build.sdImage;
  homebase-full =
    (self.nixosConfigurations.homebase-full.extendModules {
      modules = [ "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix" ];
    }).config.system.build.sdImage;

  offsite-minimal =
    (self.nixosConfigurations.offsite-minimal.extendModules {
      modules = [
        "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"
      ];
    }).config.system.build.sdImage;
  offsite-full =
    (self.nixosConfigurations.offsite-full.extendModules {
      modules = [
        "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"
      ];
    }).config.system.build.sdImage;
}
