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
    # nix-topology checks connections and networks, not parents: an unknown one would draw an empty node.
    (
      { config, lib, ... }:
      {
        assertions = lib.mapAttrsToList (_: node: {
          assertion = node.parent == null || config.nodes ? ${node.parent};
          message = "topology: nodes.${node.id}.parent refers to an unknown node '${node.parent}'";
        }) config.nodes;
      }
    )

    # nix-topology's ELK renderer, with more room between ports in the network view:
    # there it places them closer than their labels (name, addresses) need, so the labels of a node with several interfaces overlap.
    # A node is as tall as its image, so a taller one spreads its ports. Replaces the renderer module, so `output` stays the result (it is read-only, a second definition can't change it).
    (
      {
        config,
        lib,
        pkgs,
        ...
      }@args:
      let
        elk = "${inputs.nix-topology}/topology/renderers/elk";
        network = (import "${elk}/network.nix" args).diagram;
        spaced = network // {
          children = map (
            child:
            # elk-to-svg makes the node's image its minimum size and keeps an explicit height; one or two ports
            # fit next to any image, and a smaller height would squash it.
            if lib.hasPrefix "children.node:" child.id && lib.length child.ports or [ ] > 2 then
              child // { height = 45 * lib.length child.ports; }
            else
              child
          ) network.children;
        };
      in
      {
        disabledModules = [ elk ];

        # The replaced module's options.
        options.renderers.elk = {
          overviews = {
            services.enable = lib.mkEnableOption "a services overview in the main output" // {
              default = true;
            };
            networks.enable = lib.mkEnableOption "a networks overview in the main output" // {
              default = true;
            };
          };
          output = lib.mkOption {
            type = lib.types.path;
            readOnly = true;
            description = "The derivation containing the rendered output";
          };
        };

        config.renderers.elk.output = pkgs.runCommand "topology-diagrams" { } ''
          mkdir -p $out
          cp ${(import "${elk}/main.nix" args).render} $out/main.svg
          cp ${(import "${elk}/lib.nix" args).mkRender "network" spaced} $out/network.svg
        '';
      }
    )

    (
      { config, lib, ... }:
      let
        inherit (config.lib.topology) mkConnection mkInternet mkRouter;
        inherit (self) inventory;

        address = node: [ inventory.${node}.ip ];
        # nix-topology needs a network's whole style, it has no defaults for the parts.
        style = primaryColor: pattern: {
          inherit primaryColor pattern;
          secondaryColor = null;
        };
      in
      {
        # Fixed colours (nix-topology's palette where it has the tone), so a new network doesn't shift the others.
        # Zones follow the traffic-light convention: the warmer, the less trusted.
        # Red is the internet, warm tones the carriers outside, green the trusted LAN and VPN (orange is the convention's DMZ; there is none here).
        # Real networks are solid, shares (storage, sync) dashed.
        networks = {
          internet = {
            name = "Internet";
            style = style "#e05f65" "solid";
          };
          # A network per provider, so the network view shows the way out: device -> provider -> internet.
          magenta = {
            name = "Magenta";
            style = style "#e46fc4" "solid";
          };
          drei = {
            name = "3";
            style = style "#f9a872" "solid";
          };
          spusu = {
            name = "spusu";
            style = style "#fcb3a0" "solid";
          };
          home = {
            name = "Home Network";
            cidrv4 = "10.0.0.0/8";
            style = style "#9dd68d" "solid";
          };
          vpn = {
            name = "VPN Network";
            cidrv4 = "100.64.0.0/10";
            style = style "#78dba9" "solid";
          };
          # The commercial tunnel out (vpn-gateway): a way to the internet like the carriers, so a warm tone.
          vpn-provider = {
            name = "VPN Provider";
            style = style "#ff757f" "solid";
          };
          storage = {
            name = "NVMe-oF Storage";
            style = style "#9378de" "dashed";
          };
          nfs = {
            name = "NFS Shares";
            style = style "#f1cf8a" "dashed";
          };
        };

        # Hosts declare their own node (topology.self): this is what lies outside the flake.
        nodes = {
          internet = mkInternet {
            connections = [
              (mkConnection "magenta" "upstream")
              (mkConnection "drei" "upstream")
              (mkConnection "spusu" "upstream")
              (mkConnection "vpn-provider" "upstream")
              (mkConnection "vps" "enX0")
            ];
          };

          magenta = {
            name = "Magenta";
            deviceType = "provider";
            hardware.info = "ISP, mobile carrier";
            interfaces = {
              upstream.network = "internet";
              access = {
                network = "magenta";
                physicalConnections = [
                  (mkConnection "gateway" "WAN")
                  (mkConnection "phone" "SIM")
                ];
              };
            };
          };
          drei = {
            name = "3";
            deviceType = "provider";
            hardware.info = "Mobile carrier";
            interfaces = {
              upstream.network = "internet";
              access = {
                network = "drei";
                physicalConnections = [ (mkConnection "phone" "eSIM") ];
              };
            };
          };
          spusu = {
            name = "spusu";
            deviceType = "provider";
            hardware.info = "Mobile carrier";
            interfaces = {
              upstream.network = "internet";
              access = {
                network = "spusu";
                physicalConnections = [ (mkConnection "phone-mother" "SIM") ];
              };
            };
          };

          # The gateway VM (vpn-gateway) connects its tunnel to `access`.
          vpn-provider = {
            name = "VPN Provider";
            deviceType = "provider";
            hardware.info = "VPN provider";
            interfaces = {
              upstream.network = "internet";
              access.network = "vpn-provider";
            };
          };

          gateway = mkRouter "Gateway" {
            info = "GL-MT6000";
            # A group shares its network. The free ports are a group of their own, so they show without one: in the network view a port with a network draws a line to it.
            interfaceGroups = [
              [ "WAN" ]
              [
                "LAN 2"
                "LAN 3"
              ]
              [
                "WAN/LAN 1"
                "LAN 4"
                "LAN 5"
              ]
              [ "Wi-Fi" ]
            ];
            interfaces = {
              WAN.network = "magenta";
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
              Wi-Fi = mkConnection "phone" "wlan0";
            };
          };

          nas = {
            deviceType = "device";
            hardware.info = "TrueNAS";
            interfaces = {
              # Also the bridge its VMs sit on (truenas-vm-hardware-configuration).
              enp6s0.addresses = address "nas";
              enp7s0 = { };
            };
            # TrueNAS apps, found through the reverse proxy (external-services) under their subdomain.
            services = {
              mail-reports.name = "DMARC Report Viewer";
              manga.name = "Suwayomi";
              manga-nadja.name = "Suwayomi";
              track.name = "Dawarich";
            };
          };

          phone = {
            name = "Phone";
            deviceType = "phone";
            hardware.info = "Google Pixel 6a";
            interfaces = {
              wlan0 = { };
              SIM.network = "magenta";
              eSIM.network = "drei";
            };
            services.syncthing.name = "Syncthing";
          };

          # Not on the home networks: online through its carrier, in the Syncthing mesh (its interface is derived below).
          phone-mother = {
            name = "Phone (Mama)";
            deviceType = "phone";
            interfaces.SIM.network = "spusu";
            services.syncthing.name = "Syncthing";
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
        icons.devices.provider.file = pkgs.fetchurl (
          lucideIcon "radio-tower" "sha256-pDBPyDE72IQw29J+P9LbrZ/ESK3P9UAnjxXPZ5OGW84="
        );
        icons.devices.phone.file = pkgs.fetchurl (
          lucideIcon "smartphone" "sha256-HGgRU3hztxkQNAIIKuqpii3cUdLlpHQzC5mUDbWsXzA="
        );

        icons.services = lib.mapAttrs (_: source: { file = pkgs.fetchurl source; }) {
          attic = lucideIcon "package" "sha256-KjDQvOZ7kEExmTHPCPOua5+4sVhuryNCuW2y7jOB9zI=";
          dns = lucideIcon "globe" "sha256-lf2Cb0vMZyr7sc2syhR6capE11h38Xxaq5mSKEoJarE=";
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
          vpn-gateway = lucideIcon "globe-lock" "sha256-KACnkz0wF2i7e4DAOeavCzyH+spwytbgNKGaz4o4gac=";
          woodpecker-agents = woodpecker;
          woodpecker-server = woodpecker;
        };
      }
    )

    # Derived: the public DNS records (dns.zones), one line per name with its types.
    # An A record is on the machine it points at (a dynamic one, the home connection's IP, on the gateway, which forwards the traffic);
    # every other type (MX, SRV, TXT, TLSA, ...) on the host declaring it.
    (
      { lib, ... }:
      let
        hosts = removeAttrs self.inventory [ "privateSubnets" ];
        nodeOf =
          value:
          if lib.isAttrs value then
            "gateway"
          else
            lib.findFirst (node: hosts.${node}.ip or null == value) null (lib.attrNames hosts);
        recordsOf =
          host: zone: name: type: record:
          let
            fqdn =
              if
                lib.elem name [
                  "@"
                  ""
                ]
              then
                zone
              else
                "${name}.${zone}";
          in
          if type == "A" then
            map (value: {
              node = nodeOf value;
              inherit fqdn;
              label = if lib.isAttrs value then "A (dynamic)" else "A";
            }) record.values
          else
            [
              {
                node = host.config.networking.hostName;
                inherit fqdn;
                label = type;
              }
            ];
        records = lib.concatMap (
          host:
          lib.concatLists (
            lib.mapAttrsToList (
              zone: names:
              lib.concatLists (
                lib.mapAttrsToList (
                  name: types:
                  lib.concatLists (
                    lib.mapAttrsToList (recordsOf host zone name) (lib.filterAttrs (_: record: record != null) types)
                  )
                ) names
              )
            ) (host.config.dns.zones or { })
          )
        ) (lib.attrValues self.nixosConfigurations);
      in
      {
        nodes = lib.mkMerge (
          lib.mapAttrsToList
            (
              _: same:
              let
                inherit (lib.head same) node fqdn;
              in
              {
                ${node}.services.dns = {
                  name = "DNS records";
                  details.${fqdn}.text = lib.concatStringsSep ", " (
                    lib.sort lib.lessThan (lib.unique (map (record: record.label) same))
                  );
                };
              }
            )
            (
              lib.groupBy (record: "${record.node} ${record.fqdn}") (
                lib.filter (record: record.node != null) records
              )
            )
        );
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

        # A link from the serving node to the consumer, with the names of the consumer's shares as its addresses.
        link = interface: network: consumer: server: shares: {
          ${nodeOf server}.interfaces.${interface} = {
            inherit network;
            virtual = true;
            physicalConnections = [ (config.lib.topology.mkConnection consumer interface) ];
          };
          ${consumer}.interfaces.${interface} = {
            inherit network;
            virtual = true;
            addresses = shares;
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
            lib.mapAttrsToList (name: target: link "nvme-of" "storage" host target.address [ name ]) (
              lib.filterAttrs (_: target: target.enable) system.nvme-of.targets
            )
          )
          # One NFS link per server, with all mounts from it.
          ++
            lib.mapAttrsToList
              (
                server: mountPoints:
                link "nfs" "nfs" host server (
                  # The export's last directory.
                  lib.unique (map (mountPoint: baseNameOf nfs.${mountPoint}.device) mountPoints)
                )
              )
              (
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

    # Derived: the Syncthing mesh (syncthing-mesh), as an interface listing the shared folders on every node in it,
    # connected to the always-on server (allFolders) if there is one, else to every node sharing a folder with it.
    (
      { config, lib, ... }:
      let
        hosts = removeAttrs self.inventory [ "privateSubnets" ];
        configs = map (host: host.config) (lib.attrValues self.nixosConfigurations);
        labels = lib.unique (
          lib.concatMap (config: lib.attrNames config.syncthing-mesh.folders or { }) configs
        );
        nodeOf =
          device:
          lib.findFirst (node: hosts.${node}.syncthingId or null == device.id) null (lib.attrNames hosts);
        devices = lib.filterAttrs (_: device: nodeOf device != null) (
          lib.foldl' (acc: config: acc // config.syncthing-mesh.devices or { }) { } configs
        );
        labelsOf = device: if device.allFolders then labels else lib.attrNames device.folders;
        servers = map nodeOf (lib.attrValues (lib.filterAttrs (_: device: device.allFolders) devices));
        # Each pair once: from the node that sorts first.
        peersOf =
          device:
          let
            node = nodeOf device;
          in
          if servers != [ ] then
            lib.optionals (!lib.elem node servers) servers
          else
            map nodeOf (
              lib.attrValues (
                lib.filterAttrs (
                  _: other: nodeOf other > node && lib.any (label: lib.elem label (labelsOf other)) (labelsOf device)
                ) devices
              )
            );
      in
      {
        networks = lib.mkIf (devices != { }) {
          syncthing = {
            name = "Syncthing";
            style = {
              primaryColor = "#5fe1ff";
              secondaryColor = null;
              pattern = "dashed";
            };
          };
        };

        nodes = lib.mapAttrs' (
          _: device:
          lib.nameValuePair (nodeOf device) {
            interfaces.syncthing = {
              network = "syncthing";
              virtual = true;
              addresses = labelsOf device;
              addressFormatter = lib.concatStringsSep ", ";
              physicalConnections = map (peer: config.lib.topology.mkConnection peer "syncthing") (
                peersOf device
              );
            };
          }
        ) devices;
      }
    )
  ];
}
