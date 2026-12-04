{ inputs, ... }: {
  flake = {
    nixosModules.t490 = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      networking.hostName = "t490";

      services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/fprint"
        ];
      };

      services.syncthing.settings = {
        devices = {
          "PC".id = "CSVMGRE-LEDIB6X-3ME5AAK-SAGLOZT-4V4DLTV-QVENHSF-G3US2MQ-AY42XQ6";
          "X1".id = "NQ3ILWR-IVXDJMJ-6UJ35ZW-RCIDFIJ-6OLVR7Z-5AFP4KQ-5GKIRYR-P3DFIQG";
          "C13".id = "Z772XKE-BMVCH4A-EAEK7BB-OWAKU4B-PZXVOTD-X2GNNK6-3FHLOBA-2Z23MQI";
        };

        folders."Sync".devices = [
          "PC"
          "X1"
          "C13"
        ];
        folders."Game Saves".devices = [
          "PC"
          "X1"
          "C13"
        ];
      };

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          "Sync"
          ".config/syncthing"
        ];
      };
    };
  };
}
