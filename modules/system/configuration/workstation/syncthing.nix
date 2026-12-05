{ inputs, ... }: {
  flake = {
    nixosModules.syncthing =
      { config, lib, ... }:
      let
        # Every workstation syncs with all the others, keyed by hostname.
        workstations = {
          pc = "CSVMGRE-LEDIB6X-3ME5AAK-SAGLOZT-4V4DLTV-QVENHSF-G3US2MQ-AY42XQ6";
          x1 = "NQ3ILWR-IVXDJMJ-6UJ35ZW-RCIDFIJ-6OLVR7Z-5AFP4KQ-5GKIRYR-P3DFIQG";
          c13 = "Z772XKE-BMVCH4A-EAEK7BB-OWAKU4B-PZXVOTD-X2GNNK6-3FHLOBA-2Z23MQI";
          t490 = "NEVWVYV-FVIGVLD-IT6PRCO-KHRUWY3-ADNINYS-3JXKLNR-EFMVMML-YC26XQH";
        };
        peers = lib.attrNames (lib.removeAttrs workstations [ config.networking.hostName ]);
      in
      {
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
                ]
                ++ peers;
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
                devices = [ "Server" ] ++ peers;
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
            }
            // lib.genAttrs peers (name: {
              id = workstations.${name};
            });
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
