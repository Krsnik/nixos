{ inputs, ... }: {
  flake = {
    nixosModules.impermanence = { config, lib, ... }: {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = lib.mkIf config.boot.loader.limine.secureBoot.enable {
        directories = [
          "/var/lib/sbctl"
        ];
      };
    };

    nixosModules.secure-boot = { config, ... }: {
      assertions = [
        {
          assertion = config.boot.loader.limine.enable;
          message = "Secure Boot is only supported with the Limine bootloader. Please enable it first or update the configuration to support another bootloader.";
        }
      ];

      boot.loader.limine.secureBoot = {
        enable = true;
        autoGenerateKeys = true;
        autoEnrollKeys.enable = true;
      };
    };
  };
}
