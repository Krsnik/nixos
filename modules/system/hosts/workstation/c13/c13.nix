{ inputs, ... }: {
  flake = {
    nixosModules.c13 = { config, ... }: {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      networking.hostName = "c13";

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
          "T490".id = "NEVWVYV-FVIGVLD-IT6PRCO-KHRUWY3-ADNINYS-3JXKLNR-EFMVMML-YC26XQH";
        };

        folders."Sync".devices = [
          "PC"
          "X1"
          "T490"
        ];
        folders."Game Saves".devices = [
          "PC"
          "X1"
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
