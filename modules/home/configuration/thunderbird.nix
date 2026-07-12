{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.thunderbird = {
      programs.thunderbird = {
        enable = true;

        profiles."kristian" = {
          isDefault = true;
          withExternalGnupg = true;
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".thunderbird"
          ".cache/thunderbird"
        ];
      };
    };
  };
}
