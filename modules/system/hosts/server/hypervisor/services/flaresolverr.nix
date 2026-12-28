{ self, ... }: {
  flake = {
    nixosModules.flaresolverr = self.lib.sandbox "flaresolverr" ({
      topology.name = "FlareSolverr";

      vm = {
        vcpu = 2;
        memorySize = 1536;
        memoryPriority = "low";
      };
      vpnGateway = "vpn-gateway";

      # Reached only through the reverse proxy: prowlarr uses it through the domain.
      expose.flaresolverr = {
        port = 8191;
        # A challenge can take up to prowlarr's request timeout (60s by default), longer than nginx's default.
        vhost.locations."/".extraConfig = "proxy_read_timeout 120s;";
      };

      nixos =
        {
          config,
          sandbox,
          ...
        }:
        {

          services.flaresolverr = {
            enable = true;
            inherit (sandbox.expose.flaresolverr) port;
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
    });
  };
}
