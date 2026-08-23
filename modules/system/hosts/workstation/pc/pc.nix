{ inputs, ... }: {
  flake = {
    nixosModules.pc = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      networking.hostName = "pc";

      programs.bash.shellAliases = {
        nrs = "sudo nixos-rebuild switch --flake /etc/nixos#pc";
        nrb = "sudo nixos-rebuild boot --flake /etc/nixos#pc";
      };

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

      # This value determines the NixOS release from which the default
      # settings for stateful data, like file locations and database versions
      # on your system were taken. It`s perfectly fine and recommended to leave
      # this value at the release version of the first install of this system.
      # Before changing this value read the documentation for this option
      # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
      system.stateVersion = "24.11"; # Did you read the comment?
    };
  };
}
