{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.keepassxc = {
      programs.keepassxc = {
        enable = true;

        autostart = true;
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/keepassxc"
          ".cache/keepassxc"
        ];
      };
    };
  };
}
