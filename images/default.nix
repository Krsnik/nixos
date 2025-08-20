{ self, nixpkgs }:
let
  makeSdImage =
    {
      nixosConfiguration,
      zfs ? true,
    }:
    let
      module =
        if !zfs then
          "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64-new-kernel-no-zfs-installer.nix"
        else
          "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix";
    in
    (nixosConfiguration.extendModules { modules = [ module ]; }).config.system.build.sdImage;
in
{
  homebase-minimal = makeSdImage {
    nixosConfiguration = self.nixosConfigurations."homebase-minimal";
  };

  homebase-full = makeSdImage {
    nixosConfiguration = self.nixosConfigurations."homebase";
  };

  offsite-minimal = makeSdImage {
    nixosConfiguration = self.nixosConfigurations."offsite-minimal";
    zfs = false;
  };

  offsite-full = makeSdImage {
    nixosConfiguration = self.nixosConfigurations."offsite";
    zfs = false;
  };
}
