{ inputs, ... }: {
  flake = {
    nixosModules.t490 = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      # Use the systemd-boot EFI boot loader.
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/fprint"
        ];
      };

      programs.bash.shellAliases = {
        nrs = "sudo nixos-rebuild switch --flake /etc/nixos#t490";
        nrb = "sudo nixos-rebuild boot --flake /etc/nixos#t490";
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

      # This option defines the first version of NixOS you have installed on this particular machine,
      # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
      #
      # Most users should NEVER change this value after the initial install, for any reason,
      # even if you've upgraded your system to a new NixOS release.
      #
      # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
      # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
      # to actually do that.
      #
      # This value being lower than the current NixOS release does NOT mean your system is
      # out of date, out of support, or vulnerable.
      #
      # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
      # and migrated your data accordingly.
      #
      # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
      system.stateVersion = "25.05"; # Did you read the comment?
    };
  };
}
