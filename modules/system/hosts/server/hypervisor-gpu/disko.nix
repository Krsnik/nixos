{ inputs, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    nixosModules.hypervisor-gpu-disko = {
      imports = [
        inputs.disko.nixosModules.default
      ];

      # TODO: make modular with lib
      disko.devices =
        let
          device = "/dev/vda";
        in
        {
          # TODO: make modular with lib
          disk = {
            "main" = {
              inherit device;

              type = "disk";
              content = {
                type = "gpt";
                partitions = {
                  ESP = {
                    type = "EF00";
                    size = "512M";
                    content = {
                      type = "filesystem";
                      format = "vfat";
                      mountpoint = "/boot";
                      mountOptions = [ "umask=0077" ];
                    };
                  };
                  root = {
                    size = "100%";
                    content = {
                      type = "filesystem";
                      format = "ext4";
                      mountpoint = "/";
                    };
                  };
                };
              };
            };
          };
        };
    };
  };
}
