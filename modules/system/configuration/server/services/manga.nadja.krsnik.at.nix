{ config, ... }: {
  flake = {
    nixosModules."manga.nadja.krsnik.at" =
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
        public = true;
        port = 9457;
        host = config.flake.inventory.nas.ip;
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
        ) config.services.nginx.virtualHosts."manga.nadja.krsnik.at".listen;

        security.acme = lib.mkIf public {
          acceptTerms = true;
          defaults.email = "red.acme@krsnik.at";
        };

        services.nginx = {
          enable = true;

          virtualHosts."manga.nadja.krsnik.at" = {
            inherit listen;

            forceSSL = public;
            enableACME = public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              extraConfig = ''
                client_max_body_size 512M;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
              '';
            };

            extraConfig = ''
              ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
              ${if !public then "deny all;" else ""}
            '';
          };
        };
      };
  };
}
