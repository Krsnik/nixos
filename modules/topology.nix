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
          storage.name = "NVMe-oF Storage";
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
                (mkConnection "c13" "wlp1s0")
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
              neko.name = "Neko";
              ersatztv.name = "ErsatzTV";
            };
          };

          anki-sync-server.interfaces.ens2.addresses = address "anki-sync-server";
          forgejo.interfaces.ens2.addresses = address "forgejo";
          keycloak = {
            interfaces.ens2.addresses = address "keycloak";
            services.keycloak.name = "Keycloak";
          };
          logseq = {
            interfaces.ens2.addresses = address "logseq";
            services.logseq.name = "Logseq";
          };
          passbolt = {
            interfaces.ens2.addresses = address "passbolt";
            services.passbolt.name = "Passbolt";
          };
          woodpecker-server = {
            interfaces.ens2.addresses = address "woodpecker-server";
            services.woodpecker-server.name = "Woodpecker";
          };
          woodpecker-agents = {
            interfaces.ens2.addresses = address "woodpecker-agents";
            services.woodpecker-agents.name = "Woodpecker Agents";
          };
          attic = {
            interfaces.ens2.addresses = address "attic";
            services.attic.name = "Attic";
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
            wlp1s0 = { };
            tailscale0 = { };
          };
          t490 = {
            hardware.info = "ThinkPad T490";
            interfaces = {
              wlp0s20f3 = { };
              tailscale0 = { };
            };
          };
        };
      }
    )

    # Derived: every vhost of the reverse proxies, on the service of the node it proxies to.
    (
      { lib, ... }:
      let
        hosts = removeAttrs self.inventory [ "privateSubnets" ];
        nodeOf =
          proxy: target:
          let
            address = lib.head (builtins.match "[a-z]+://([^:/]+).*" target);
          in
          lib.findFirst (node: hosts.${node}.ip or null == address) proxy (lib.attrNames hosts);
        proxies = lib.filterAttrs (_: host: host.options ? reverse-proxy.domains) self.nixosConfigurations;
      in
      {
        nodes = lib.mkMerge (
          lib.concatLists (
            lib.mapAttrsToList (
              proxy: host:
              lib.mapAttrsToList (
                name: vhost:
                lib.optionalAttrs (vhost.locations."/".proxyPass or null != null) {
                  ${
                    nodeOf proxy vhost.locations."/".proxyPass
                  }.services.${vhost.topologyService}.details."https://${name}".text =
                    if vhost.public then "public" else "LAN/tailnet only";
                }
              ) host.config.services.nginx.virtualHosts
            ) proxies
          )
        );
      }
    )

    # Derived: the NVMe-oF targets of every host and microvm, as a storage link from the node serving them.
    (
      { config, lib, ... }:
      let
        hosts = removeAttrs self.inventory [ "privateSubnets" ];
        nodeOf =
          address: lib.findFirst (node: hosts.${node}.ip or null == address) address (lib.attrNames hosts);
        systems = lib.concatMap (
          host:
          [ host.config ] ++ lib.mapAttrsToList (_: vm: vm.config.config) (host.config.microvm.vms or { })
        ) (lib.attrValues self.nixosConfigurations);
        targets = lib.concatMap (
          system:
          lib.optionals system.nvme-of.enable (
            map (target: target // { consumer = system.networking.hostName; }) (
              lib.filter (target: target.enable) (lib.attrValues system.nvme-of.targets)
            )
          )
        ) (lib.filter (system: system ? nvme-of) systems);
      in
      {
        nodes = lib.mkMerge (
          map (target: {
            ${nodeOf target.address}.interfaces.nvme-of = {
              network = "storage";
              virtual = true;
              physicalConnections = [ (config.lib.topology.mkConnection target.consumer "nvme-of") ];
            };
            ${target.consumer}.interfaces.nvme-of = {
              network = "storage";
              virtual = true;
              addresses = lib.attrNames target.mounts;
              addressFormatter = lib.concatStringsSep ", ";
            };
          }) targets
        );
      }
    )
  ];
}
