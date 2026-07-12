{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.obs-studio = { pkgs, ... }: {
      programs.obs-studio = {
        enable = true;

        plugins = with pkgs.obs-studio-plugins; [
          obs-source-record
        ];
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/obs-studio"
          ".local/share/flatpak/db" # xdg-desktop-portal permission store (e.g. screencast "Remember this selection")
        ];
      };
    };
  };
}
