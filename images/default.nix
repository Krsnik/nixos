{ inputs }:
{
  homebase-minimal =
    (inputs.self.nixosConfigurations.homebase-minimal.extendModules {
      modules = [ "${inputs.nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix" ];
    }).config.system.build.sdImage;
  homebase-full =
    (inputs.self.nixosConfigurations.homebase-full.extendModules {
      modules = [ "${inputs.nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix" ];
    }).config.system.build.sdImage;

  offsite-minimal =
    (inputs.self.nixosConfigurations.offsite-minimal.extendModules {
      modules = [
        "${inputs.nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"
      ];
    }).config.system.build.sdImage;
  offsite-full =
    (inputs.self.nixosConfigurations.offsite-full.extendModules {
      modules = [
        "${inputs.nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"
      ];
    }).config.system.build.sdImage;
}
