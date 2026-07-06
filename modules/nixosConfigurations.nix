{
  inputs,
  self,
  config,
  ...
}:
{
  flake = {
    nixosConfigurations =
      let
        makeNixosSystem =
          {
            system, # str
            hardwareConfiguration, # list[attrSet]
            systemConfiguration ? [ ],
            overlays ? [ ],
            allowUnfreePredicate ? (_: false),
          }:
          inputs.nixpkgs.lib.nixosSystem {
            pkgs = import inputs.nixpkgs {
              inherit system overlays;

              config = {
                inherit allowUnfreePredicate;
                allowUnfree = true;
              };
            };

            modules = hardwareConfiguration ++ systemConfiguration;
          };

        makeServerNixosSystem =
          {
            system, # str
            hardwareConfiguration, # list[attrSet]
            extraSystemConfiguration ? [ ],
            extraOverlays ? [ ],
            extraAllowUnfreePredicate ? (_: false),
          }:
          makeNixosSystem {
            inherit system hardwareConfiguration;
            overlays = extraOverlays ++ [ ];
            allowUnfreePredicate = extraAllowUnfreePredicate;
            systemConfiguration = extraSystemConfiguration ++ [ ];
          };

        makeWorkstationNixosSystem =
          {
            system, # str
            hardwareConfiguration, # list[attrSet]
            extraSystemConfiguration ? [ ],
            extraHomeConfiguration ? [ ],
            extraOverlays ? [ ],
            extraAllowUnfreePredicate ? (_: false),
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
              config.flake.nixosModules.syncthing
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
              config.flake.homeModules.obs-studio
              config.flake.homeModules.opencode
              config.flake.homeModules.packages
              config.flake.homeModules.spicetify
              config.flake.homeModules.starship
              config.flake.homeModules.thunderbird
              config.flake.homeModules.vscode
              config.flake.homeModules.zed
            ];
          in
          makeNixosSystem {
            inherit system hardwareConfiguration;
            overlays = extraOverlays ++ [
              inputs.nur.overlays.default
              inputs.vscode-extensions.overlays.default
              self.overlays.unstable
            ];
            allowUnfreePredicate = extraAllowUnfreePredicate;
            systemConfiguration = systemConfiguration ++ [
              {
                # Home Manager
                imports = [
                  inputs.home-manager.nixosModules.home-manager
                ];

                home-manager = {
                  useGlobalPkgs = true;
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
          system = "x86_64-linux";
          hardwareConfiguration = [
            config.flake.nixosModules.pc-hardware-configuration
            config.flake.nixosModules.pc-disko
          ];
          extraSystemConfiguration = [
            config.flake.nixosModules.secrets
            config.flake.nixosModules.gpu-fan-control
            (
              { config, ... }:
              {
                # Most wayland compositors need this
                hardware.nvidia = {
                  open = false;
                  branch = "legacy_580";
                  modesetting.enable = true;

                  # Fix graphical corruption on suspend/resume
                  # https://nixos.wiki/wiki/Nvidia#Fix_graphical_corruption_on_suspend.2Fresume
                  powerManagement.enable = true;
                };

                services.xserver.videoDrivers = [ "nvidia" ];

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

                # This value determines the NixOS release from which the default
                # settings for stateful data, like file locations and database versions
                # on your system were taken. It`s perfectly fine and recommended to leave
                # this value at the release version of the first install of this system.
                # Before changing this value read the documentation for this option
                # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
                system.stateVersion = "24.11"; # Did you read the comment?
              }
            )
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.pc
          ];
          extraOverlays = [
            self.overlays.obs-studio-with-cuda
          ];
        };

        x1 = makeWorkstationNixosSystem {
          system = "x86_64-linux";
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
            config.flake.nixosModules.x1-hardware-configuration
            config.flake.nixosModules.x1-disko
          ];
          extraSystemConfiguration = [
            {
              services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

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
          system = "x86_64-linux";
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd
            config.flake.nixosModules.c13-hardware-configuration
            config.flake.nixosModules.c13-disko
          ];
          extraSystemConfiguration = [
            {
              services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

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
          system = "x86_64-linux";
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
          system = "aarch64-linux";
          hardwareConfiguration = [ ];
          extraSystemConfiguration = [
            config.flake.nixosModules.outage-detector
            config.flake.nixosModules.vpn-server
            config.flake.nixosModules.blocky
            config.flake.nixosModules.ssh
            config.flake.nixosModules.cloudns
          ];
        };
      };
  };
}
