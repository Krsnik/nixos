{ inputs, self, ... }: {
  imports = [
    inputs.nix-topology.flakeModule
  ];

  # Every NixOS host imports this so nix-topology can extract its interfaces and services.
  flake.nixosModules.topology = {
    imports = [
      inputs.nix-topology.nixosModules.default
    ];
  };

  # Everything that is not extracted from a host: networks, non-NixOS devices, cabling, addresses and services nix-topology does not know.
  perSystem.topology.modules = [
    (
      { config, lib, ... }:
      let
        inherit (config.lib.topology) mkConnection mkInternet mkRouter;
        inherit (self) inventory;

        # homebase's reverse proxy is the record of what runs on the NAS.
        nasServices =
          lib.mapAttrs'
            (vhost: _: rec {
              name = lib.replaceStrings [ "." ] [ "-" ] (lib.removeSuffix ".krsnik.at" vhost);
              value = {
                inherit name;
                info = "https://${vhost}";
              };
            })
            (
              lib.filterAttrs (
                _: vhost: lib.hasInfix "//${inventory.nas.ip}:" (toString (vhost.locations."/".proxyPass or null))
              ) self.nixosConfigurations.homebase.config.services.nginx.virtualHosts
            );

        address = node: [ inventory.${node}.ip ];
      in
      {
        networks = {
          internet.name = "Internet";
          home = {
            name = "Home Network";
            cidrv4 = "10.0.0.0/8";
          };
          vpn = {
            name = "VPN Network";
            cidrv4 = "100.64.0.0/10";
          };
        };

        nodes = {
          internet = mkInternet {
            connections = [
              (mkConnection "gateway" "WAN")
              (mkConnection "vps" "enX0")
            ];
          };

          gateway = mkRouter "Gateway" {
            info = "GL-MT6000";
            interfaceGroups = [
              [
                "WAN"
                "WAN/LAN 1"
              ]
              [
                "LAN 2"
                "LAN 3"
                "LAN 4"
                "LAN 5"
              ]
              [ "Wi-Fi" ]
            ];
            interfaces = {
              WAN.network = "internet";
              "LAN 2" = {
                network = "home";
                addresses = address "gateway";
              };
              Wi-Fi = {
                network = "home";
                type = "wifi";
              };
            };
            connections = {
              "LAN 2" = mkConnection "nas" "enp6s0";
              "LAN 3" = mkConnection "pc" "enp6s0";
              Wi-Fi = [
                (mkConnection "x1" "wlp0s20f3")
                (mkConnection "c13" "wlp0s20f3")
                (mkConnection "t490" "wlp0s20f3")
              ];
            };
          };

          nas = {
            deviceType = "device";
            hardware.info = "TrueNAS";
            interfaces = {
              enp6s0 = {
                addresses = address "nas";
                # The bridge the NAS's VMs sit on.
                physicalConnections = [
                  (mkConnection "homebase" "ens2")
                  (mkConnection "hypervisor" "ens2")
                  (mkConnection "hypervisor-gpu" "ens2")
                ];
              };
              enp7s0 = { };
            };
            services = nasServices;
          };

          vps = {
            hardware.info = "Gandi Cloud VPS";
            interfaces.enX0.addresses = address "vps";
            services = {
              mailserver = {
                name = "Mailserver";
                info = "mail.krsnik.at";
              };
              radicale.info = "https://cal.krsnik.at";
              roundcube = {
                name = "Roundcube";
                info = "Webmail";
              };
            };
          };

          homebase = {
            parent = "nas";
            guestType = "vm";
            interfaces = {
              ens2.addresses = address "homebase";
              tailscale0 = {
                network = "vpn";
                physicalConnections = map (host: mkConnection host "tailscale0") [
                  "pc"
                  "x1"
                  "c13"
                  "t490"
                ];
              };
            };
          };

          hypervisor = {
            parent = "nas";
            guestType = "vm";
            interfaces.ens2.addresses = address "hypervisor";
          };

          hypervisor-gpu = {
            parent = "nas";
            guestType = "vm";
            interfaces.ens2.addresses = address "hypervisor-gpu";
            services = {
              jellyfin.info = "https://theater.krsnik.at";
              seerr.info = "https://requests.krsnik.at";
              neko = {
                name = "Neko";
                info = "https://neko.krsnik.at";
              };
              ersatztv = {
                name = "ErsatzTV";
                info = "https://tv.krsnik.at";
              };
            };
          };

          anki-sync-server = {
            interfaces.ens2.addresses = address "anki-sync-server";
            services.anki.info = "https://anki.krsnik.at";
          };
          forgejo.interfaces.ens2.addresses = address "forgejo";
          keycloak = {
            interfaces.ens2.addresses = address "keycloak";
            services.keycloak = {
              name = "Keycloak";
              info = "https://auth.krsnik.at";
            };
          };
          logseq = {
            interfaces.ens2.addresses = address "logseq";
            services.logseq = {
              name = "Logseq";
              info = "https://notes.krsnik.at";
              details = {
                sync.text = "https://sync.notes.krsnik.at";
                publish.text = "https://blog.krsnik.at";
              };
            };
          };
          passbolt = {
            interfaces.ens2.addresses = address "passbolt";
            services.passbolt = {
              name = "Passbolt";
              info = "https://pass.krsnik.at";
            };
          };
          woodpecker-server = {
            interfaces.ens2.addresses = address "woodpecker-server";
            services.woodpecker-server = {
              name = "Woodpecker";
              info = "https://ci.krsnik.at";
            };
          };
          woodpecker-agents = {
            interfaces.ens2.addresses = address "woodpecker-agents";
            services.woodpecker-agents.name = "Woodpecker Agents";
          };
          attic = {
            interfaces.ens2.addresses = address "attic";
            services.attic = {
              name = "Attic";
              info = "https://nix-cache.krsnik.at";
            };
          };

          # Workstations configure their network at runtime (NetworkManager, tailscale), so declare the interfaces here.
          pc.interfaces = {
            enp6s0 = { };
            tailscale0 = { };
          };
          x1 = {
            hardware.info = "ThinkPad X1 Carbon Gen 7";
            interfaces = {
              wlp0s20f3 = { };
              tailscale0 = { };
            };
          };
          c13.interfaces = {
            wlp0s20f3 = { }; # TODO: right name
            tailscale0 = { };
          };
          t490 = {
            hardware.info = "ThinkPad T490";
            interfaces = {
              wlp0s20f3 = { }; # TODO: right name
              tailscale0 = { };
            };
          };
        };
      }
    )
  ];
}
