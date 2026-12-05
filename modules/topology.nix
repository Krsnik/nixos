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
          nfs.name = "NFS Shares";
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
            # TrueNAS apps, found through the reverse proxy (external-services) under their subdomain.
            services = {
              cleanuparr.name = "Cleanuparr";
              flaresolverr.name = "FlareSolverr";
              mail-reports.name = "DMARC Report Viewer";
              manga.name = "Suwayomi";
              manga-nadja.name = "Suwayomi";
              prowlarr.name = "Prowlarr";
              qbittorrent.name = "qBittorrent";
              radarr.name = "Radarr";
              sonarr.name = "Sonarr";
              syncthing.name = "Syncthing";
              track.name = "Dawarich";
            };
          };

          vps = {
            hardware.info = "Gandi Cloud VPS";
            interfaces.enX0.addresses = address "vps";
            services = {
              mailserver = {
                name = "Mailserver";
                info = (self.lib.configOf "vps").mailserver.fqdn;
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

    # Icons nix-topology doesn't ship: every service without an icon uses icons.services.<its id>.
    # From dashboard-icons (pinned), the project itself, or Lucide where there is no logo.
    (
      { lib, pkgs, ... }:
      let
        dashboardIcon = file: hash: {
          url = "https://raw.githubusercontent.com/homarr-labs/dashboard-icons/a3b1928ca23eb004d33577c7473474aeb0d58bef/${lib.last (lib.splitString "." file)}/${file}";
          inherit hash;
        };
        # The white web UI logo
        woodpecker = {
          url = "https://raw.githubusercontent.com/woodpecker-ci/woodpecker/3f041edb04d0bae4266a090f072aa317e918dd12/web/src/assets/logo.svg";
          hash = "sha256-/Wxjh1LP0A1rH6xBzFd3fgmLp0+fKb31COf1fLIfHmg=";
        };
        # Generic icons for projects without a logo.
        lucideIcon = name: hash: {
          url = "https://unpkg.com/lucide-static@0.460.0/icons/${name}.svg";
          postFetch = "sed -i -e 's/currentColor/#e3e6eb/' -e 's/^<svg$/<svg /' $out";
          inherit hash;
        };
        suwayomi = dashboardIcon "suwayomi.svg" "sha256-sKUvVz6WbQya/HEMckGYc/FNGwovGSEaq3hJoNx9O5o=";
      in
      {
        icons.services = lib.mapAttrs (_: source: { file = pkgs.fetchurl source; }) {
          attic = lucideIcon "package" "sha256-KjDQvOZ7kEExmTHPCPOua5+4sVhuryNCuW2y7jOB9zI=";
          mail-reports = lucideIcon "mail-check" "sha256-g9RV7vV2B9L3X4JjSV3mlpxE7NrZ4nRqdZeuf+7bvwY=";
          cleanuparr = dashboardIcon "cleanuparr.png" "sha256-WzIlMvq9WIdj98+DVLHoAUxhHJfzPBeH4Z2ug70ucG0=";
          ersatztv = dashboardIcon "ersatztv.svg" "sha256-uwBmM/aAYdR78WO3jEQOqDo/jwCR4mOlI4D8o3+inn4=";
          flaresolverr = dashboardIcon "flaresolverr.svg" "sha256-wSrYWY9PqpJoVXtRlwssQsOUYbgXiuiPrvOggIjkTbs=";
          keycloak = dashboardIcon "keycloak.svg" "sha256-jVlka3lXb7wUKO8fmmnWqVVf/zGt3TxIFMAfN4CrG5Y=";
          logseq = dashboardIcon "logseq.svg" "sha256-EvPItrYd6zYOPdUqdrVNOLvP+Cwm+kFYaGczocp8PDs=";
          mailserver = {
            url = "https://gitlab.com/simple-nixos-mailserver/nixos-mailserver/-/raw/2b861e9647772607810df270d7a69de448b2a8de/docs/logo.png";
            hash = "sha256-eAhCNWfkTELHSAqa2lVUIy6raOGRRj/51ehE/2cAEFA=";
          };
          manga = suwayomi;
          manga-nadja = suwayomi;
          neko = dashboardIcon "neko-light.svg" "sha256-bXJr/tZtP6pbpFR3rL1k6umWaz2j4f7mQuhox0x3G/8=";
          passbolt = dashboardIcon "passbolt.svg" "sha256-tWJM7tnkmfcYgonjmCaFnlD/OPes68XsNZ5ZTp4e43Q=";
          qbittorrent = dashboardIcon "qbittorrent.svg" "sha256-3GpeIIea03tuk2fMyRQ/35A1H0DrCMIAzX0AP/GxwnU=";
          roundcube = dashboardIcon "roundcube.svg" "sha256-g/2/CnGic7OKXwh041ZfCgAK5dADEBW5c9Q6tdpRPaw=";
          syncthing = dashboardIcon "syncthing.svg" "sha256-ZdFDD3UivqBQclmSnwAz18YlOdFHV9fG9bYldOtNotM=";
          track = dashboardIcon "dawarich.svg" "sha256-FldcLGj8BoOcxe9F7r6alyxbM6kfpiE0BjVsqHownUM=";
          volumes = lucideIcon "hard-drive" "sha256-S24yRQz+OOjGm/GhdeoiE5Wtb3s8CfCzkIe6xx7I4zc=";
          woodpecker-agents = woodpecker;
          woodpecker-server = woodpecker;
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

    # Derived: the NVMe-oF targets and NFS mounts of every host and microvm, as a storage link from the node serving
    # them, and the microvms' volumes.
    (
      { config, lib, ... }:
      let
        hosts = removeAttrs self.inventory [ "privateSubnets" ];
        nodeOf =
          address: lib.findFirst (node: hosts.${node}.ip or null == address) address (lib.attrNames hosts);
        systems = lib.concatMap (
          host:
          [ host.config ] ++ map (vm: vm.config.config) (lib.attrValues (host.config.microvm.vms or { }))
        ) (lib.attrValues self.nixosConfigurations);

        # A link from the serving node to the consumer, with the consumer's mount points as its addresses.
        link = interface: network: consumer: server: mountPoints: {
          ${nodeOf server}.interfaces.${interface} = {
            inherit network;
            virtual = true;
            physicalConnections = [ (config.lib.topology.mkConnection consumer interface) ];
          };
          ${consumer}.interfaces.${interface} = {
            inherit network;
            virtual = true;
            addresses = mountPoints;
            addressFormatter = lib.concatStringsSep ", ";
          };
        };

        linksOf =
          system:
          let
            host = system.networking.hostName;
            nfs = lib.filterAttrs (
              _: fs:
              lib.elem fs.fsType [
                "nfs"
                "nfs4"
              ]
            ) system.fileSystems;
          in
          lib.optionals (system.nvme-of.enable or false) (
            map (target: link "nvme-of" "storage" host target.address (lib.attrNames target.mounts)) (
              lib.filter (target: target.enable) (lib.attrValues system.nvme-of.targets)
            )
          )
          # One NFS link per server, with all mounts from it.
          ++ lib.mapAttrsToList (link "nfs" "nfs" host) (
            lib.groupBy (mountPoint: lib.head (lib.splitString ":" nfs.${mountPoint}.device)) (
              lib.attrNames nfs
            )
          );

        # Volume images on the VM's node, no link; the /nix/store share every VM has is left out.
        volumesOf =
          name: vm:
          lib.optionalAttrs (vm.enable && vm.volumes != { }) {
            ${name}.services.volumes = {
              name = "Volumes";
              details = lib.mapAttrs' (
                _: volume:
                lib.nameValuePair volume.mountPoint {
                  text = "${toString (volume.size / 1024)} GiB image${lib.optionalString vm.resetVolumesOnRestart ", reset on restart"}";
                }
              ) vm.volumes;
            };
          };
      in
      {
        nodes = lib.mkMerge (
          lib.concatMap linksOf systems
          ++ lib.concatMap (host: lib.mapAttrsToList volumesOf (host.config.microvm-services or { })) (
            lib.attrValues self.nixosConfigurations
          )
        );
      }
    )
  ];
}
