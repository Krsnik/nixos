{ inputs, config, ... }: {
  flake = {
    nixosConfigurations =
      let
        makeNixosSystem =
          {
            hardwareConfiguration, # list[attrSet]
            systemConfiguration ? [ ],
          }:
          inputs.nixpkgs.lib.nixosSystem {
            modules = [ config.flake.nixosModules.nixpkgs ] ++ hardwareConfiguration ++ systemConfiguration;
          };

        makeServerNixosSystem =
          {
            hardwareConfiguration, # list[attrSet]
            extraSystemConfiguration ? [ ],
          }:
          makeNixosSystem {
            inherit hardwareConfiguration;
            systemConfiguration = extraSystemConfiguration ++ [ ];
          };

        makeWorkstationNixosSystem =
          {
            hardwareConfiguration, # list[attrSet]
            extraSystemConfiguration ? [ ],
            extraHomeConfiguration ? [ ],
          }:
          let
            systemConfiguration = extraSystemConfiguration ++ [
              config.flake.nixosModules.audio
              config.flake.nixosModules.common
              config.flake.nixosModules.desktop
              config.flake.nixosModules.impermanence
              config.flake.nixosModules.nix
              config.flake.nixosModules.packages
              config.flake.nixosModules.printing
              config.flake.nixosModules.secrets
              config.flake.nixosModules.syncthing
              config.flake.nixosModules.users
              config.flake.nixosModules.virtualisation
              config.flake.nixosModules.vpn-client
            ];
            homeConfiguration = extraHomeConfiguration ++ [
              config.flake.homeModules.nvim
              config.flake.homeModules.default
              config.flake.homeModules.direnv
              config.flake.homeModules.emacs
              config.flake.homeModules.firefox
              config.flake.homeModules.fonts
              config.flake.homeModules.git
              config.flake.homeModules.gnome
              config.flake.homeModules.gpg
              config.flake.homeModules.jj
              config.flake.homeModules.keepassxc
              config.flake.homeModules.mpv
              config.flake.homeModules.nix-index-database
              config.flake.homeModules.nixpkgs
              config.flake.homeModules.obs-studio
              config.flake.homeModules.opencode
              config.flake.homeModules.packages
              config.flake.homeModules.spicetify
              config.flake.homeModules.ssh
              config.flake.homeModules.starship
              config.flake.homeModules.thunderbird
              config.flake.homeModules.vscode
              config.flake.homeModules.zed
            ];
          in
          makeNixosSystem {
            inherit hardwareConfiguration;
            systemConfiguration = systemConfiguration ++ [
              {
                # Home Manager
                imports = [
                  inputs.home-manager.nixosModules.home-manager
                ];

                home-manager = {
                  useGlobalPkgs = false;
                  useUserPackages = true;
                  users.kristian.imports = homeConfiguration;
                  backupFileExtension = "bak";
                };
              }
            ];
          };
      in
      {
        pc = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.pc-hardware-configuration
            config.flake.nixosModules.pc-disko
            config.flake.nixosModules.pc-gpu
          ];
          extraSystemConfiguration = [
            {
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
            }
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.pc
          ];
        };

        x1 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
            config.flake.nixosModules.x1-hardware-configuration
            config.flake.nixosModules.x1-disko
          ];
          extraSystemConfiguration = [
            {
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
            }
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.x1
          ];
        };

        c13 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd
            config.flake.nixosModules.c13-hardware-configuration
            config.flake.nixosModules.c13-disko
          ];
          extraSystemConfiguration = [
            {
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
            }
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.c13
          ];
        };

        t490 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t490
            config.flake.nixosModules.t490-hardware-configuration
            config.flake.nixosModules.t490-disko
          ];
          extraSystemConfiguration = [
            {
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
            }
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.t490
          ];
        };

        homebase = makeServerNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.homebase-hardware-configuration
          ];
          extraSystemConfiguration = [
            # config.flake.nixosModules.outage-detector # TODO: enable and fix evaluation error
            config.flake.nixosModules.vpn-server
            config.flake.nixosModules.blocky
            config.flake.nixosModules.ssh-server
            config.flake.nixosModules.cloudns
            config.flake.nixosModules."anki.krsnik.at"
            config.flake.nixosModules."ci.krsnik.at"
            config.flake.nixosModules."dmarc.krsnik.at"
            config.flake.nixosModules."flaresolverr.krsnik.at"
            config.flake.nixosModules."git.krsnik.at"
            config.flake.nixosModules."manga.krsnik.at"
            config.flake.nixosModules."manga.nadja.krsnik.at"
            config.flake.nixosModules."neko.krsnik.at"
            config.flake.nixosModules."plex.krsnik.at"
            config.flake.nixosModules."prowlarr.krsnik.at"
            config.flake.nixosModules."qbittorrent.krsnik.at"
            config.flake.nixosModules."radarr.krsnik.at"
            config.flake.nixosModules."share.krsnik.at"
            config.flake.nixosModules."sonarr.krsnik.at"
            config.flake.nixosModules."syncthing.krsnik.at"
            config.flake.nixosModules."theater.krsnik.at"
            config.flake.nixosModules."track.krsnik.at"
          ];
        };
      };
  };
}
