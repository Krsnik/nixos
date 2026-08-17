{ config, ... }: {
  flake = {
    nixosModules.vpn-server =
      let
        domain = "vpn.krsnik.at";
      in
      { config, ... }: {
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
            server_url = "https://${domain}";
            ip_prefixes = [ "100.64.0.0/10" ];

            # Add our custom DNS with blocky.
            dns = {
              magic_dns = true;
              base_domain = "krsnik.internal";
              nameservers.global = [ config.flake.deploy.nodes.homebase.hostname ];
            };
          };
        };

        services.nginx.virtualHosts.${domain} = {
          forceSSL = true;
          enableACME = true;

          locations."/" = {
            proxyPass = "http://localhost:${toString config.services.headscale.port}";
            proxyWebsockets = true;
          };
        };

        environment.systemPackages = [ config.services.headscale.package ];
      };
  };
}
