{ inputs, self, ... }:
let
  name = "vpn-gateway";

  # Every VPN gateway: an inventory entry's `vpnGateway` must name one of them.
  gateways = [ name ];

  # The LAN NIC, named by its MAC (systemd.network.links below): the kernel's name follows the PCI slot, which moves
  # whenever microvm.nix adds a device (the balloon moved it from enp0s3 to enp0s4, and the kill switch dropped everything).
  nic = "lan";

  # The tunnel. Its account-specific values (the device's key and address, the server) are secrets
  # in secrets/services/vpn-gateway.sops.yaml under `tunnel/` (docs/vpn-gateway.md).
  tunnel = {
    interface = "wg-vpn";
    # The provider's network and node in the topology (modules/topology.nix).
    topology = "vpn-provider";
  };
  wgQuickService = "wg-quick-${tunnel.interface}.service";

  # Policy routing: the clients' forwarded traffic uses this table, which only has the tunnel (and a blackhole behind it).
  table = 51820;
  rulePriority = 100;

  # Every inventory entry that names this gateway (docs/vpn-gateway.md).
  clients = builtins.attrNames (
    inputs.nixpkgs.lib.filterAttrs (
      _: node: builtins.isAttrs node && (node.vpnGateway or null) == name
    ) self.inventory
  );
  clientIps = map (client: self.inventory.${client}.ip) clients;
in
{
  flake = {
    # A shared VPN connection for microvms: one tunnel (one device at the provider) for every client, and the kill switch lives here.
    # Clients keep the LAN direct and send everything else here (vpn-gateway-client); the gateway forwards it into the tunnel and nowhere else,
    # so with the tunnel down their internet traffic is dropped instead of leaking through the router.
    nixosModules.service-vpn-gateway = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.monitored
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/vpn-gateway.sops.yaml";
        # From the device's WireGuard configuration at the VPN provider (Linux, any one server):
        secrets = {
          # [Interface] PrivateKey
          "tunnel/privateKey" = { };
          # [Interface] Address, the IPv4 one only (e.g. 10.99.0.2/32)
          "tunnel/address" = { };
          # [Peer] PublicKey
          "tunnel/publicKey" = { };
          # [Peer] Endpoint, an IP (no DNS is needed before the tunnel is up), e.g. 203.0.113.1:51820
          "tunnel/endpoint" = { };
          # The provider's resolver, only reachable through the tunnel (its DNS line, or its documentation)
          "tunnel/dns" = { };
        };

        # Rendered at activation; a changed value reconnects the tunnel.
        # Table: only the clients' traffic (and the DNS forwarder's) goes through the tunnel;
        # the gateway's own (deploys, the tunnel itself) stays in main.
        templates."${tunnel.interface}.conf" = {
          restartUnits = [ wgQuickService ];
          content = ''
            [Interface]
            PrivateKey = ${config.sops.placeholder."tunnel/privateKey"}
            Address = ${config.sops.placeholder."tunnel/address"}
            Table = ${toString table}

            [Peer]
            PublicKey = ${config.sops.placeholder."tunnel/publicKey"}
            Endpoint = ${config.sops.placeholder."tunnel/endpoint"}
            AllowedIPs = 0.0.0.0/0
            PersistentKeepalive = 25
          '';
        };

        # The forwarder's upstream; dnsmasq rereads it as its own user.
        templates."dns-servers" = {
          owner = "dnsmasq";
          restartUnits = [ "dnsmasq.service" ];
          content = ''
            server=${config.sops.placeholder."tunnel/dns"}
          '';
        };
      };

      # The clients' resolver: forwards to the provider's through the tunnel, so their DNS fails closed with it
      # and the provider's resolver stays out of the repository. Only the clients may query it (firewall below).
      services.dnsmasq = {
        enable = true;
        # The gateway itself keeps resolving through the LAN.
        resolveLocalQueries = false;
        settings = {
          listen-address = self.inventory.${name}.ip;
          # Binds once DHCP has given the address.
          bind-dynamic = true;
          no-resolv = true;
          no-hosts = true;
          servers-file = config.sops.templates."dns-servers".path;
        };
      };

      systemd.services.dnsmasq = {
        wants = [ "sops-install-secrets.service" ];
        after = [ "sops-install-secrets.service" ];
      };

      topology.self = {
        services.${name}.name = "VPN Gateway";
        interfaces.${tunnel.interface} = {
          network = tunnel.topology;
          virtual = true;
          physicalConnections = [ (config.lib.topology.mkConnection tunnel.topology "access") ];
        };
      };

      # The tunnel is IPv4 only, and nothing should leave through the router over IPv6 either.
      networking.enableIPv6 = false;

      boot.kernel.sysctl = {
        "net.ipv4.ip_forward" = 1;
        # The clients' gateway is on their own link, so the kernel would otherwise suggest they use the router instead.
        "net.ipv4.conf.all.send_redirects" = 0;
        "net.ipv4.conf.default.send_redirects" = 0;
      };

      # The tunnel's health from the outside: an up interface says nothing, only a recent handshake means the provider
      # still accepts the device (an expired account looks exactly like a server that never answers).
      services.prometheus.exporters.wireguard.enable = true;

      monitoring = {
        scrape.wireguard.port = config.services.prometheus.exporters.wireguard.port;

        # WireGuard renews the handshake every 2 minutes while the tunnel works.
        rules.wireguard = [
          {
            alert = "WireguardNoHandshake";
            expr = "time() - wireguard_latest_handshake_seconds > 300";
            for = "5m";
            labels.severity = "critical";
            annotations.summary = "{{ $labels.instance }}: {{ $labels.interface }} has had no handshake for {{ $value | humanizeDuration }} (provider down, account expired?)";
          }
        ];
      };

      networking.wg-quick.interfaces.${tunnel.interface}.configFile =
        config.sops.templates."${tunnel.interface}.conf".path;

      systemd.services."wg-quick-${tunnel.interface}" = {
        wants = [ "sops-install-secrets.service" ];
        after = [ "sops-install-secrets.service" ];
      };

      # The LAN link, by MAC, with DHCP for the address as before (networkd, microvm.nix's default in guests).
      # The clients' forwarded traffic uses the tunnel's table. Its blackhole stays when the tunnel's route goes,
      # so their traffic never falls through to main and the router.
      systemd.network = {
        links."10-lan" = {
          matchConfig.MACAddress = self.inventory.${name}.mac;
          linkConfig.Name = nic;
        };

        networks."10-lan" = {
          matchConfig.MACAddress = self.inventory.${name}.mac;
          networkConfig = {
            DHCP = "ipv4";
            IPv6AcceptRA = false;
            LinkLocalAddressing = "no";
          };
          routingPolicyRules =
            map (ip: {
              From = "${ip}/32";
              IncomingInterface = nic;
              Table = table;
              Priority = rulePriority;
            }) clientIps
            # The forwarder's upstream queries into the tunnel too, but its answers to the clients stay on the LAN.
            ++ map (ip: {
              To = "${ip}/32";
              Table = 254; # main
              Priority = rulePriority - 10;
            }) clientIps
            ++ [
              {
                User = "dnsmasq";
                Table = table;
                Priority = rulePriority - 5;
              }
            ];
          routes = [
            {
              Type = "blackhole";
              Destination = "0.0.0.0/0";
              Table = table;
              Metric = 4096;
            }
          ];
        };

        # wg-quick adds the tunnel's route to that table, which networkd would otherwise remove as foreign whenever it reconfigures.
        config.networkConfig.ManageForeignRoutes = false;
      };

      networking.firewall = {
        # Replies from the internet arrive on the tunnel, whose addresses main routes through the LAN.
        checkReversePath = "loose";

        # The kill switch: the clients may only be forwarded into the tunnel, and only replies come back.
        # The FORWARD policy stays DROP even when the firewall is stopped.
        extraCommands = ''
          iptables -w -P FORWARD DROP

          # The DNS forwarder, for the clients only. -I: ahead of the chain's final refuse rule, as firewall-from does.
          ${lib.concatMapStrings (ip: ''
            iptables -w -I nixos-fw -p udp -s ${ip} --dport 53 -j nixos-fw-accept
            iptables -w -I nixos-fw -p tcp -s ${ip} --dport 53 -j nixos-fw-accept
          '') clientIps}

          iptables -w -N vpn-forward 2>/dev/null || iptables -w -F vpn-forward
          iptables -w -D FORWARD -j vpn-forward 2>/dev/null || true
          iptables -w -I FORWARD 1 -j vpn-forward
          iptables -w -A vpn-forward -i ${tunnel.interface} -o ${nic} -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
          ${lib.concatMapStrings (ip: ''
            iptables -w -A vpn-forward -i ${nic} -o ${tunnel.interface} -s ${ip} -j ACCEPT
          '') clientIps}

          iptables -w -t nat -N vpn-nat 2>/dev/null || iptables -w -t nat -F vpn-nat
          iptables -w -t nat -D POSTROUTING -j vpn-nat 2>/dev/null || true
          iptables -w -t nat -A POSTROUTING -j vpn-nat
          iptables -w -t nat -A vpn-nat -o ${tunnel.interface} -j MASQUERADE

          # The tunnel's MTU is smaller than the clients' LAN MTU.
          iptables -w -t mangle -N vpn-mss 2>/dev/null || iptables -w -t mangle -F vpn-mss
          iptables -w -t mangle -D FORWARD -j vpn-mss 2>/dev/null || true
          iptables -w -t mangle -A FORWARD -j vpn-mss
          iptables -w -t mangle -A vpn-mss -o ${tunnel.interface} -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
        '';

        extraStopCommands = ''
          iptables -w -D FORWARD -j vpn-forward 2>/dev/null || true
          iptables -w -t nat -D POSTROUTING -j vpn-nat 2>/dev/null || true
          iptables -w -t mangle -D FORWARD -j vpn-mss 2>/dev/null || true
        '';
      };
    };

    # For a microvm whose inventory entry sets `vpnGateway`: internet traffic through that gateway, the LAN direct.
    nixosModules.vpn-gateway-client =
      { config, lib, ... }:
      let
        gateway = self.inventory.${config.networking.hostName}.vpnGateway or null;
        valid = lib.elem gateway gateways;
        # The LAN resolver (blocky) and the domains of the reverse proxy's vhosts, which only it knows.
        homebase = self.nixosConfigurations.homebase.config;
      in
      {
        # Read by the gateway's host (nixosModules.vpn-gateway) to check that every client in the inventory imports this module.
        options.vpn-gateway-client.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          readOnly = true;
          internal = true;
          description = "Whether this machine is a VPN gateway client; set by importing the module.";
        };

        config = {
          assertions = [
            {
              # dhcpcd would ignore the LAN link below and take the router's default route.
              assertion = config.networking.useNetworkd;
              message = "vpn-gateway-client: ${config.networking.hostName} must use systemd-networkd (networking.useNetworkd), which the LAN link configuration below is written for.";
            }
            {
              assertion = valid;
              message = "vpn-gateway-client: set `vpnGateway` in inventory.${config.networking.hostName} to one of ${lib.concatStringsSep ", " gateways} (is ${builtins.toJSON gateway}), so a gateway lets this machine through.";
            }
          ];

          # Its way out in the topology: through the gateway's tunnel, not the LAN it physically takes to get there.
          topology.self.interfaces.vpn = lib.mkIf valid {
            network = tunnel.topology;
            virtual = true;
            physicalConnections = [ (config.lib.topology.mkConnection gateway tunnel.interface) ];
          };

          # Otherwise the router's advertisements give it an IPv6 default route around the tunnel.
          networking.enableIPv6 = false;

          # The LAN link, by MAC, ahead of the guests' default DHCP network: DHCP for the address only, no routes and no DNS
          # from the router, and the default route via the gateway. The LAN subnet stays on-link, so NFS, NVMe-oF and homebase are direct.
          systemd.network.networks."10-lan" = lib.mkIf valid {
            matchConfig.MACAddress = self.inventory.${config.networking.hostName}.mac;
            networkConfig = {
              DHCP = "ipv4";
              IPv6AcceptRA = false;
              LinkLocalAddressing = "no";
            };
            dhcpV4Config = {
              UseGateway = false;
              UseRoutes = false;
              UseDNS = false;
              UseDomains = false;
            };
            routes = [ { Gateway = self.inventory.${gateway}.ip; } ];

            # Split DNS: the services' own domains from blocky on homebase (their vhosts are private, and reached over the
            # LAN), only those (routing domains, never the default route), everything else from the provider below.
            dns = [ "${self.inventory.homebase.ip}:${toString homebase.services.blocky.settings.ports.dns}" ];
            domains = map (domain: "~${domain}") homebase.reverse-proxy.domains;
            networkConfig.DNSDefaultRoute = false;
          };

          # Everything else from the gateway's forwarder, which resolves through the tunnel (systemd-resolved's global DNS).
          # The LAN's resolver would resolve it outside the tunnel.
          networking.nameservers = lib.mkIf valid [ self.inventory.${gateway}.ip ];
        };
      };

    nixosModules.vpn-gateway =
      { config, lib, ... }:
      let
        # Inventory entries that ask for a gateway.
        requested = lib.filterAttrs (_: node: builtins.isAttrs node && node ? vpnGateway) self.inventory;
        enabledVms = lib.filterAttrs (_: vm: vm.enable) config.microvm-services;
        importsClient = vm: config.microvm.vms.${vm}.config.config.vpn-gateway-client.enable or false;
      in
      {
        imports = [ self.nixosModules.microvm-services ];

        microvm-services.${name}.modules = [ self.nixosModules.service-vpn-gateway ];

        assertions =
          lib.mapAttrsToList (node: { vpnGateway, ... }: {
            assertion = lib.elem vpnGateway gateways;
            message = "inventory.${node}.vpnGateway is \"${vpnGateway}\", which is no VPN gateway (one of ${lib.concatStringsSep ", " gateways}).";
          }) requested
          # The gateway lets such a VM through, but without the client module its traffic still leaves through the router.
          ++ lib.mapAttrsToList (vm: _: {
            assertion = importsClient vm;
            message = "microvm ${vm} sets `vpnGateway` in the inventory but doesn't import self.nixosModules.vpn-gateway-client, so its traffic would bypass the tunnel.";
          }) (lib.intersectAttrs requested enabledVms);
      };
  };
}
