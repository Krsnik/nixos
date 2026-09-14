{ inputs, self, ... }:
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

      networking.firewall = {
        allowedUDPPorts = [ config.services.tailscale.port ];
      };

      services.headscale = {
        enable = true;

        address = "0.0.0.0";
        port = 8080;

        settings = {
          server_url = "https://${subdomain}.${domain}";
          ip_prefixes = [ "100.64.0.0/10" ];

          # Add our custom DNS with blocky.
          dns = {
            magic_dns = true;
            base_domain = "krsnik.internal";
            nameservers.global = [ self.inventory.homebase.ip ];
          };
        };
      };

      services.nginx.virtualHosts."${subdomain}.${domain}" = {
        forceSSL = true;
        enableACME = true;

        locations."/" = {
          proxyPass = "http://localhost:${toString config.services.headscale.port}";
          proxyWebsockets = true;
        };
      };

      environment.systemPackages = [ config.services.headscale.package ];
    };

    nixosModules.cloudns = { config, ... }: {
      imports = [
        inputs.cloudns.nixosModules.default
      ];

      cloudns.settings.api.${config.sops.secrets.cloudflare-api-key.path}.${domain} = [ subdomain ];
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.homebase.ip;
    };
  };
}
