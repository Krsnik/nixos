{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.firefox = { pkgs, ... }: {
      nixpkgs.overlays = [
        inputs.nur.overlays.default
      ];

      programs.firefox = {
        enable = true;

        profiles."kristian" = {
          isDefault = true;
          search.default = "ddg";
          search.force = true;

          extensions.packages = with pkgs.nur.repos.rycee.firefox-addons; [
            keepassxc-browser
            ublock-origin
            umatrix
            sponsorblock
            dearrow
            yomitan
            user-agent-string-switcher
            dictionary-german
          ];

          settings = {
            "extensions.pocket.enabled" = false;
            "services.sync.engine.addresses.available" = true;
          };
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/mozilla"
          ".cache/mozilla"
        ];
      };
    };
  };
}
