{ self, ... }:
let
  subdomain = "vpn";
  domain = "krsnik.at";
in
{
  flake = {
    nixosModules.vpn-server = { config, ... }: {
      services.tailscale = {
        enable = true;

        port = 41641;

        # To enable subnet routing.
        useRoutingFeatures = "server";
      };

      topology.self.interfaces.tailscale0.network = "vpn";

      networking.firewall.allowedUDPPorts = [ config.services.tailscale.port ];

      services.headscale = {
        enable = true;

        address = "127.0.0.1"; # only nginx talks to it
        port = 8080;

        settings = {
          server_url = "https://${subdomain}.${domain}";

          # Add our custom DNS with blocky.
          dns = {
            magic_dns = true;
            base_domain = "krsnik.internal";
            nameservers.global = [ self.inventory.homebase.ip ];
          };
        };
      };

      services.nginx.virtualHosts."${subdomain}.${domain}" = {
        public = true;
        topologyService = "headscale";

        locations."/" = {
          proxyPass = "http://${config.services.headscale.address}:${toString config.services.headscale.port}";
          proxyWebsockets = true;
        };
      };

      environment.systemPackages = [ config.services.headscale.package ];
    };
  };
}
