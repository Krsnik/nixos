{ inputs, self, ... }: {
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
              self.nixosModules.topology
              self.nixosModules.nixpkgs
              self.nixosModules.remote-deploy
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
              self.nixosModules.audio
              self.nixosModules.common
              self.nixosModules.desktop
              self.nixosModules.impermanence
              self.nixosModules.nix
              self.nixosModules.nix-cache-client
              self.nixosModules.packages
              self.nixosModules.printing
              self.nixosModules.secrets
              self.nixosModules.syncthing
              self.nixosModules.users
              self.nixosModules.virtualisation
              self.nixosModules.vpn-client
            ];
            homeConfiguration = extraHomeConfiguration ++ [
              self.homeModules.nvim
              self.homeModules.bash
              self.homeModules.citrix
              self.homeModules.claude-code
              self.homeModules.default
              self.homeModules.direnv
              self.homeModules.firefox
              self.homeModules.fonts
              self.homeModules.git
              self.homeModules.gnome
              self.homeModules.gpg
              self.homeModules.jj
              self.homeModules.keepassxc
              self.homeModules.logseq
              self.homeModules.mpv
              self.homeModules.nix-index-database
              self.homeModules.nixpkgs
              self.homeModules.obs-studio
              self.homeModules.packages
              self.homeModules.podman
              self.homeModules.prismlauncher
              self.homeModules.spicetify
              self.homeModules.ssh
              self.homeModules.starship
              self.homeModules.thunderbird
              self.homeModules.vscode
              self.homeModules.zed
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
            self.nixosModules.pc-hardware-configuration
            self.nixosModules.pc-disko
            self.nixosModules.pc-gpu
          ];
          extraSystemConfiguration = [
            self.nixosModules.pc
            self.nixosModules.secure-boot
          ];
          extraHomeConfiguration = [
            self.homeModules.pc
          ];
        };

        x1 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
            self.nixosModules.x1-hardware-configuration
            self.nixosModules.x1-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.x1
            self.nixosModules.secure-boot
          ];
          extraHomeConfiguration = [
            self.homeModules.x1
          ];
        };

        c13 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd
            self.nixosModules.c13-hardware-configuration
            self.nixosModules.c13-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.c13
          ];
          extraHomeConfiguration = [
            self.homeModules.c13
          ];
        };

        t490 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t490
            self.nixosModules.t490-hardware-configuration
            self.nixosModules.t490-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.t490
            self.nixosModules.secure-boot
          ];
          extraHomeConfiguration = [
            self.homeModules.t490
          ];
        };

        homebase = makeServerNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.homebase-hardware-configuration
            self.nixosModules.homebase-disko
          ];
          extraSystemConfiguration = [
            # self.nixosModules.outage-detector # TODO: enable and fix evaluation error
            self.nixosModules.homebase
            self.nixosModules.dns-sync
            self.nixosModules.nix-cache-client
            self.nixosModules.vpn-server
            self.nixosModules.blocky
            self.nixosModules.reverse-proxy
            self.nixosModules.external-services
            self.nixosModules."anki.krsnik.at"
            self.nixosModules."auth.krsnik.at"
            self.nixosModules."ci.krsnik.at"
            self.nixosModules."git.krsnik.at"
            self.nixosModules."manga.krsnik.at"
            self.nixosModules."manga.nadja.krsnik.at"
            self.nixosModules."neko.krsnik.at"
            self.nixosModules."nix-cache.krsnik.at"
            self.nixosModules."notes.krsnik.at"
            self.nixosModules."sync.notes.krsnik.at"
            self.nixosModules."blog.krsnik.at"
            self.nixosModules."pass.krsnik.at"
            self.nixosModules."requests.krsnik.at"
            self.nixosModules."share.krsnik.at"
            self.nixosModules."theater.krsnik.at"
            self.nixosModules."tv.krsnik.at"
          ];
        };

        hypervisor = makeServerNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.homebase-hardware-configuration
            self.nixosModules.hypervisor-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.hypervisor
            self.nixosModules.anki-sync-server
            self.nixosModules.forgejo
            self.nixosModules.keycloak
            self.nixosModules.logseq
            self.nixosModules.nix-cache
            self.nixosModules.nix-cache-client
            self.nixosModules.passbolt
            self.nixosModules.woodpecker-agents
            self.nixosModules.woodpecker-server
          ];
        };

        hypervisor-gpu = makeServerNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.homebase-hardware-configuration
            self.nixosModules.hypervisor-gpu-hardware-configuration
            self.nixosModules.hypervisor-gpu-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.hypervisor-gpu
            self.nixosModules.ersatztv
            self.nixosModules.jellyfin
            self.nixosModules.neko
            self.nixosModules.nix-cache-client
            self.nixosModules.seerr
          ];
        };

        vps = makeServerNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.gandicloud-hardware-configuration
          ];
          extraSystemConfiguration = [
            self.nixosModules.vps
            self.nixosModules.mailserver
            self.nixosModules.radicale
            self.nixosModules.webmail
          ];
        };
      };
  };
}
