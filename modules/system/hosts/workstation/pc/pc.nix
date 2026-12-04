{ inputs, ... }: {
  flake = {
    nixosModules.pc = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      networking.hostName = "pc";

      services.syncthing.settings = {
        devices = {
          "X1".id = "NQ3ILWR-IVXDJMJ-6UJ35ZW-RCIDFIJ-6OLVR7Z-5AFP4KQ-5GKIRYR-P3DFIQG";
          "C13".id = "Z772XKE-BMVCH4A-EAEK7BB-OWAKU4B-PZXVOTD-X2GNNK6-3FHLOBA-2Z23MQI";
          "T490".id = "NEVWVYV-FVIGVLD-IT6PRCO-KHRUWY3-ADNINYS-3JXKLNR-EFMVMML-YC26XQH";
        };

        folders."Sync".devices = [
          "X1"
          "C13"
          "T490"
        ];
        folders."Game Saves".devices = [
          "X1"
          "C13"
          "T490"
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
