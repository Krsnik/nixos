{ inputs, self, ... }: {
  flake = {
    nixosConfigurations =
      let
        makeNixosSystem =
          {
            hardwareConfiguration, # list[attrSet]
            systemConfiguration ? [ ],
          }:
          # The configuration's name is the hostname.
          name:
          inputs.nixpkgs.lib.nixosSystem {
            modules = [
              self.nixosModules.topology
              self.nixosModules.remote-deploy
              self.nixosModules.podman-prune
              self.nixosModules.podman-load-once
              {
                networking.hostName = name;
                system.stateVersion = self.inventory.${name}.stateVersion;
              }
              # The hardware, detected from the machine's report (`just facter <name>`).
              (inputs.nixpkgs.lib.optionalAttrs (builtins.pathExists "${self}/facter/${name}.json") {
                hardware.facter = {
                  reportPath = self.lib.rootPath "facter/${name}.json";
                  # The machines configure their own network (dhcpcd/networkd on servers, NetworkManager on workstations).
                  detected.dhcp.enable = false;
                };
              })
            ]
            ++ hardwareConfiguration
            ++ systemConfiguration;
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
              self.nixosModules.grayjay
              self.nixosModules.impermanence
              self.nixosModules.known-hosts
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
              self.homeModules.grayjay
              self.homeModules.jj
              self.homeModules.keepassxc
              self.homeModules.logseq
              self.homeModules.mpv
              self.homeModules.nix-index-database
              self.homeModules.obs-studio
              self.homeModules.packages
              self.homeModules.podman
              self.homeModules.prismlauncher
              self.homeModules.spicetify
              self.homeModules.ssh
              self.homeModules.starship
              self.homeModules.thunderbird
              self.homeModules.vscode
            ];
          in
          makeNixosSystem {
            inherit hardwareConfiguration;
            systemConfiguration = systemConfiguration ++ [
              (
                { config, ... }:
                {
                  # Home Manager
                  imports = [
                    inputs.home-manager.nixosModules.home-manager
                  ];

                  home-manager = {
                    useGlobalPkgs = false;
                    useUserPackages = true;
                    users.kristian = {
                      imports = homeConfiguration;
                      home.stateVersion = self.inventory.${config.networking.hostName}.homeStateVersion;
                    };
                    backupFileExtension = "bak";
                  };
                }
              )
            ];
          };
      in
      builtins.mapAttrs (name: makeSystem: makeSystem name) {
        pc = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.pc-hardware-configuration
            self.nixosModules.pc-disko
            self.nixosModules.pc-gpu
          ];
          extraSystemConfiguration = [
            self.nixosModules.secure-boot
          ];
          extraHomeConfiguration = [
            self.homeModules.pc
          ];
        };

        x1 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-7th-gen
            self.nixosModules.x1
            self.nixosModules.x1-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.fingerprint
            self.nixosModules.secure-boot
          ];
        };

        c13 = makeWorkstationNixosSystem {
          hardwareConfiguration = [
            inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x13-amd
            self.nixosModules.c13-hardware-configuration
            self.nixosModules.c13-disko
          ];
          extraSystemConfiguration = [
            self.nixosModules.c13-fingerprint
            self.nixosModules.c13-keyboard
            self.nixosModules.fingerprint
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
            self.nixosModules.fingerprint
            self.nixosModules.secure-boot
          ];
        };

        homebase = makeNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.truenas-vm
            self.nixosModules.server-disko
          ];
          systemConfiguration = [
            self.nixosModules.homebase
            self.nixosModules.server-nix
            self.nixosModules.dns-sync
            self.nixosModules.nix-cache-client
            self.nixosModules.vpn-server
            self.nixosModules.blocky
            self.nixosModules.reverse-proxy
            self.nixosModules.monitoring-agent
          ];
        };

        hypervisor = makeNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.truenas-vm
            self.nixosModules.server-disko
          ];
          systemConfiguration = [
            self.nixosModules.hypervisor
            self.nixosModules.server-nix
            self.nixosModules.anki-sync-server
            self.nixosModules.backup
            self.nixosModules.cleanuparr
            self.nixosModules.dawarich
            self.nixosModules.flaresolverr
            self.nixosModules.forgejo
            self.nixosModules.freenet
            self.nixosModules.keycloak
            self.nixosModules.logseq
            self.nixosModules.mail-reports
            self.nixosModules.monitoring
            self.nixosModules.monitoring-agent
            self.nixosModules.nix-cache
            self.nixosModules.nix-cache-client
            self.nixosModules.passbolt
            self.nixosModules.prowlarr
            self.nixosModules.qbittorrent
            self.nixosModules.radarr
            self.nixosModules.seerr
            self.nixosModules.sonarr
            self.nixosModules.syncthing-server
            self.nixosModules.vpn-gateway
            self.nixosModules.woodpecker-agents
            self.nixosModules.woodpecker-server
          ];
        };

        hypervisor-gpu = makeNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.truenas-vm
            self.nixosModules.hypervisor-gpu-nvidia
            self.nixosModules.server-disko
          ];
          systemConfiguration = [
            self.nixosModules.hypervisor-gpu
            self.nixosModules.server-nix
            self.nixosModules.ersatztv
            self.nixosModules.jellyfin
            self.nixosModules.neko
            self.nixosModules.monitoring-agent
            self.nixosModules.nix-cache-client
          ];
        };

        vps = makeNixosSystem {
          hardwareConfiguration = [
            self.nixosModules.gandicloud
            self.nixosModules.server-disko
          ];
          systemConfiguration = [
            self.nixosModules.vps
            self.nixosModules.server-nix
            self.nixosModules.mailserver
            self.nixosModules.radicale
            self.nixosModules.webmail
            self.nixosModules.monitoring-agent
          ];
        };
      };
  };
}
