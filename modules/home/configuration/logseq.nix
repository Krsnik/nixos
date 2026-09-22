{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.logseq = {
      programs.logseq = {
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
          "logseq"
          ".logseq"
          ".config/Logseq"
        ];
      };
    };
  };
}
