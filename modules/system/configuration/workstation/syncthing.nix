{ inputs, ... }: {
  flake = {
    nixosModules.syncthing = {
      # https://nixos.wiki/wiki/Syncthing
      services.syncthing = {
        enable = true;
        user = "kristian";
        dataDir = "/home/kristian";

        overrideDevices = true; # overrides any devices added or deleted through the WebUI
        overrideFolders = true; # overrides any folders added or deleted through the WebUI

        settings = {
          folders = {
            "Sync" = {
              enable = true;
              id = "l3rel-ouprr";
              ignorePerms = false;
              path = "/home/kristian/Sync";
              devices = [
                "Server"
                "Phone"
              ];
              versioning = {
                type = "simple";
                params.keep = "10";
              };
            };
            "Game Saves" = {
              enable = true;
              id = "unfmg-ggqi7";
              ignorePerms = false;
              path = "/home/kristian/Games/Saves";
              devices = [ "Server" ];
              versioning = {
                type = "simple";
                params.keep = "10";
              };
            };
          };

          devices = {
            "Server" = {
              id = "JDHNKTX-VMKTMRB-YHN5Y2G-FXHRY5R-GTVGTJK-A2Q3OQB-I4A3KHG-V3UG4A4";
              introducer = true;
            };
            "Phone" = {
              id = "PUMK5IS-ZEKVCQV-34G3KBU-Y3PV6DQ-7ZPTPSM-SC7RSLR-YP3E477-VDXEIA4";
            };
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
          "Sync"
          ".config/syncthing"
        ];
      };
    };
  };
}
