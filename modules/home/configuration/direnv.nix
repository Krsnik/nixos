{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.direnv = { config, ... }: {
      programs.direnv = {
        enable = true;

        nix-direnv.enable = true;
        enableBashIntegration = config.programs.bash.enable;
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".local/share/direnv"
        ];
      };
    };
  };
}
