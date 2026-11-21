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
            modules = [
              config.flake.nixosModules.topology
              config.flake.nixosModules.nixpkgs
              config.flake.nixosModules.remote-deploy
            ]
            ++ hardwareConfiguration
            ++ systemConfiguration;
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
              config.flake.nixosModules.nix-cache-client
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
              config.flake.homeModules.bash
              config.flake.homeModules.citrix
              config.flake.homeModules.claude-code
              config.flake.homeModules.default
              config.flake.homeModules.direnv
              config.flake.homeModules.firefox
              config.flake.homeModules.fonts
              config.flake.homeModules.git
              config.flake.homeModules.gnome
              config.flake.homeModules.gpg
              config.flake.homeModules.jj
              config.flake.homeModules.keepassxc
              config.flake.homeModules.logseq
              config.flake.homeModules.mpv
              config.flake.homeModules.nix-index-database
              config.flake.homeModules.nixpkgs
              config.flake.homeModules.obs-studio
              config.flake.homeModules.packages
              config.flake.homeModules.podman
              config.flake.homeModules.prismlauncher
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
            config.flake.nixosModules.pc
            config.flake.nixosModules.secure-boot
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
            config.flake.nixosModules.x1
            config.flake.nixosModules.secure-boot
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
            config.flake.nixosModules.c13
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
            config.flake.nixosModules.t490
            config.flake.nixosModules.secure-boot
          ];
          extraHomeConfiguration = [
            config.flake.homeModules.t490
          ];
        };

        homebase = makeServerNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.homebase-hardware-configuration
            config.flake.nixosModules.homebase-disko
          ];
          extraSystemConfiguration = [
            # config.flake.nixosModules.outage-detector # TODO: enable and fix evaluation error
            config.flake.nixosModules.homebase
            config.flake.nixosModules.nix-cache-client
            config.flake.nixosModules.vpn-server
            config.flake.nixosModules.blocky
            config.flake.nixosModules.cloudns
            config.flake.nixosModules.reverse-proxy
            config.flake.nixosModules."anki.krsnik.at"
            config.flake.nixosModules."auth.krsnik.at"
            config.flake.nixosModules."ci.krsnik.at"
            config.flake.nixosModules."cleanuparr.krsnik.at"
            config.flake.nixosModules."flaresolverr.krsnik.at"
            config.flake.nixosModules."git.krsnik.at"
            config.flake.nixosModules."mail-reports.krsnik.at"
            config.flake.nixosModules."manga.krsnik.at"
            config.flake.nixosModules."manga.nadja.krsnik.at"
            config.flake.nixosModules."neko.krsnik.at"
            config.flake.nixosModules."nix-cache.krsnik.at"
            config.flake.nixosModules."notes.krsnik.at"
            config.flake.nixosModules."sync.notes.krsnik.at"
            config.flake.nixosModules."blog.krsnik.at"
            config.flake.nixosModules."pass.krsnik.at"
            config.flake.nixosModules."prowlarr.krsnik.at"
            config.flake.nixosModules."qbittorrent.krsnik.at"
            config.flake.nixosModules."radarr.krsnik.at"
            config.flake.nixosModules."requests.krsnik.at"
            config.flake.nixosModules."share.krsnik.at"
            config.flake.nixosModules."sonarr.krsnik.at"
            config.flake.nixosModules."syncthing.krsnik.at"
            config.flake.nixosModules."theater.krsnik.at"
            config.flake.nixosModules."track.krsnik.at"
            config.flake.nixosModules."tv.krsnik.at"
          ];
        };

        hypervisor = makeServerNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.homebase-hardware-configuration
            config.flake.nixosModules.hypervisor-disko
          ];
          extraSystemConfiguration = [
            config.flake.nixosModules.hypervisor
            config.flake.nixosModules.anki-sync-server
            config.flake.nixosModules.forgejo
            config.flake.nixosModules.keycloak
            config.flake.nixosModules.logseq
            config.flake.nixosModules.nix-cache
            config.flake.nixosModules.nix-cache-client
            config.flake.nixosModules.passbolt
            config.flake.nixosModules.woodpecker-agents
            config.flake.nixosModules.woodpecker-server
          ];
        };

        hypervisor-gpu = makeServerNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.homebase-hardware-configuration
            config.flake.nixosModules.hypervisor-gpu-hardware-configuration
            config.flake.nixosModules.hypervisor-gpu-disko
          ];
          extraSystemConfiguration = [
            config.flake.nixosModules.hypervisor-gpu
            config.flake.nixosModules.ersatztv
            config.flake.nixosModules.jellyfin
            config.flake.nixosModules.neko
            config.flake.nixosModules.nix-cache-client
            config.flake.nixosModules.seerr
          ];
        };

        vps = makeServerNixosSystem {
          hardwareConfiguration = [
            config.flake.nixosModules.gandicloud-hardware-configuration
          ];
          extraSystemConfiguration = [
            config.flake.nixosModules.vps
            config.flake.nixosModules.mailserver
            config.flake.nixosModules.radicale
            config.flake.nixosModules.webmail
          ];
        };
      };
  };
}
