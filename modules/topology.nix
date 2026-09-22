{ inputs, ... }: {
  imports = [
    inputs.nix-topology.flakeModule
  ];

  flake = {
    nixosModules.topology = { config, ... }: {
      imports = [
        inputs.nix-topology.nixosModules.default
      ];

      topology = {
        networks = {
          home = {
            name = "Home Network";
            cidrv4 = "10.0.0.0/8";
          };
          vpn = {
            name = "VPN Network";
            cidrv4 = "100.64.0.0/10";
          };
        };

        nodes = with config.lib.topology; {
          internet = mkInternet { };

          vps = {
            interfaces = {
              enX0 = {
                physicalConnections = [ (mkConnection "internet" "*") ];
              };
            };
          };

          nas = {
            interfaces = {
              enp6s0 = {
                physicalConnections = [
                  (mkConnection "homebase" "ens2")
                  (mkConnection "hypervisor" "ens2")
                  (mkConnection "hypervisor-gpu" "ens2")
                ];
              };
              enp7s0 = { };
            };
            deviceType = "device";
          };

          homebase = {
            interfaces = {
              ens2 = { };
              tailscale0 = {
                network = "vpn";
                physicalConnections = [
                  (mkConnection "pc" "tailscale0")
                  (mkConnection "x1" "tailscale0")
                  (mkConnection "c13" "tailscale0")
                  (mkConnection "t490" "tailscale0")
                ];
              };
            };
          };

          pc = {
            interfaces = {
              enp6s0 = { };
              tailscale0 = { };
            };
          };

          x1 = {
            interfaces = {
              wlp0s20f3 = { };
              tailscale0 = { };
            };
          };

          c13 = {
            interfaces = {
              wlp0s20f3 = { }; # TODO: right name
              tailscale0 = { };
            };
          };

          t490 = {
            interfaces = {
              wlp0s20f3 = { }; # TODO: right name
              tailscale0 = { };
            };
          };

          hypervisor = {
            interfaces = {
              ens2 = { };
            };
          };

          hypervisor-gpu = {
            interfaces = {
              ens2 = { };
            };

            services = {
              neko = {
                name = "Neko";
              };
            };
          };

          anki-sync-server = {
            guestType = "microvm";
            interfaces = {
            };
          };

          router = mkRouter "Router" {
            hardware.info = "GL-MT6000";
            # eth1-4 are switched, wan1 is the external DSL connection
            interfaces."LAN 2".network = "home";
            interfaces.Wi-Fi.network = "home";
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
              [
                "Wi-Fi"
              ]
            ];
            connections.WAN = mkConnection "internet" "*";
            connections."LAN 2" = mkConnection "nas" "enp6s0";
            connections."LAN 3" = mkConnection "pc" "enp6s0";
            connections.Wi-Fi = [
              (mkConnection "x1" "wlp0s20f3")
              (mkConnection "c13" "wlp0s20f3")
              (mkConnection "t490" "wlp0s20f3")
            ];
          };
        };
      };
    };
  };
}
