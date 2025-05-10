{ config, ... }:
{
  services =
    let
      domain = "vpn.krsnik.at";
      port = 8080;
    in
    {
      headscale = {
        enable = true;

        address = "0.0.0.0";
        inherit port;

        settings = {
          server_url = "https://${domain}";
          ip_prefixes = [ "100.64.0.0/10" ];

          # Add our custom DNS with blocky.
          dns = {
            magic_dns = true;
            base_domain = "krsnik.lan";
            nameservers.global = [ "10.0.0.100" ];
          };
        };
      };

      nginx.virtualHosts.${domain} = {
        forceSSL = true;
        enableACME = true;

        locations."/" = {
          proxyPass = "http://localhost:${toString port}";
          proxyWebsockets = true;
        };
      };
    };

  environment.systemPackages = [ config.services.headscale.package ];
}
