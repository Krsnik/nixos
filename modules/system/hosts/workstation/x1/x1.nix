{ inputs, ... }: {
  flake = {
    nixosModules.x1 = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      networking.hostName = "x1";

      services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/fprint"
        ];
      };

      programs.bash.shellAliases = {
        nrs = "sudo nixos-rebuild switch --flake /etc/nixos#x1";
        nrb = "sudo nixos-rebuild boot --flake /etc/nixos#x1";
      };

      services.syncthing.settings = {
        devices = {
          "PC".id = "CSVMGRE-LEDIB6X-3ME5AAK-SAGLOZT-4V4DLTV-QVENHSF-G3US2MQ-AY42XQ6";
          "C13".id = "Z772XKE-BMVCH4A-EAEK7BB-OWAKU4B-PZXVOTD-X2GNNK6-3FHLOBA-2Z23MQI";
          "T490".id = "NEVWVYV-FVIGVLD-IT6PRCO-KHRUWY3-ADNINYS-3JXKLNR-EFMVMML-YC26XQH";
        };

        folders."Sync".devices = [
          "PC"
          "C13"
          "T490"
        ];
        folders."Game Saves".devices = [
          "PC"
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
      system.stateVersion = "23.11"; # Did you read the comment?
    };
  };
}
