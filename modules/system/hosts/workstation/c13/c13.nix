{ inputs, ... }: {
  flake = {
    nixosModules.c13 = {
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

      programs.bash.shellAliases = {
        nrs = "sudo nixos-rebuild switch --flake /etc/nixos#c13";
        nrb = "sudo nixos-rebuild boot --flake /etc/nixos#c13";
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

      # This value determines the NixOS release from which the default
      # settings for stateful data, like file locations and database versions
      # on your system were taken. It`s perfectly fine and recommended to leave
      # this value at the release version of the first install of this system.
      # Before changing this value read the documentation for this option
      # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
      system.stateVersion = "24.05"; # Did you read the comment?
    };
  };
}
