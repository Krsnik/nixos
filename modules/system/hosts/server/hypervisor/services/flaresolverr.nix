{ self, ... }:
let
  subdomain = "flaresolverr";
  domain = "krsnik.at";
  port = 8191;
in
{
  flake = {
    nixosModules.service-flaresolverr = {
      imports = [
        self.nixosModules.monitored
        self.nixosModules.firewall-from
        self.nixosModules.vpn-gateway-client
      ];

      topology.self.services.flaresolverr.name = "FlareSolverr";

      # Only homebase's reverse proxy (firewall-from): prowlarr uses it through the domain.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

      services.flaresolverr = {
        enable = true;
        inherit port;
      };

      # Requests and their duration per outcome, on a port of its own.
      systemd.services.flaresolverr.environment = {
        PROMETHEUS_ENABLED = "true";
        PROMETHEUS_PORT = "8192";
      };
      monitoring = {
        scrape.flaresolverr.port = 8192;
        dashboards.flaresolverr = {
          id = 19363;
          revision = 1;
          hash = "sha256-tv2XVDHifnlHF50ejOkq4woYOSuJy6rYOWlfKpOgTtE=";
        };
      };
    };

    nixosModules.flaresolverr = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.flaresolverr = {
        vcpu = 2;
        memorySize = 1536;
        modules = [ self.nixosModules.service-flaresolverr ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.flaresolverr.ip}:${toString port}";
        recommendedProxySettings = true;
        # A challenge can take up to prowlarr's request timeout (60s by default), longer than nginx's default.
        extraConfig = "proxy_read_timeout 120s;";
      };
    };
  };
}
