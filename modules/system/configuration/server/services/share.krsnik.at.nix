{ config, ... }: {
  flake = {
    nixosModules."share.krsnik.at" =
      let
        httpConfig = [
          {
            addr = "0.0.0.0";
            port = 80;
          }
        ];
        httpsConfig = [
          {
            addr = "0.0.0.0";
            port = 443;
            ssl = true;
          }
        ];
        listen = httpConfig ++ (if public then httpsConfig else [ ]);
        public = false;
        port = 50086;
        host = config.flake.deploy.nodes.hypervisor.hostname;
        allowedIPs = [
          "10.0.0.0/8"
          "100.64.0.0/10"
        ];
      in
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        networking.firewall.allowedTCPPorts = builtins.map (
          x: x.port
        ) config.services.nginx.virtualHosts."share.krsnik.at".listen;

        security.acme = lib.mkIf public {
          acceptTerms = true;
          defaults.email = "red.acme@krsnik.at";
        };

        services.nginx = {
          enable = true;

          virtualHosts."share.krsnik.at" = {
            inherit listen;

            forceSSL = public;
            enableACME = public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              recommendedProxySettings = true;
            };

            extraConfig = ''
              client_max_body_size 0M;
              ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
              ${if !public then "deny all;" else ""}
            '';
          };
        };
      };
  };
}
