{ config, ... }: {
  flake = {
    nixosModules."theater.krsnik.at" =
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
        port = 8096;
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
        ) config.services.nginx.virtualHosts."theater.krsnik.at".listen;

        security.acme = lib.mkIf public {
          acceptTerms = true;
          defaults.email = "red.acme@krsnik.at";
        };

        services.nginx = {
          enable = true;

          virtualHosts."theater.krsnik.at" = {
            inherit listen;

            forceSSL = public;
            enableACME = public;

            locations = {
              "= /" = {
                return = "302 http://$host/web/";
              };

              "/" = {
                proxyPass = "http://${host}:${toString port}";
                extraConfig = ''
                  proxy_set_header Host $host;
                  proxy_set_header X-Real-IP $remote_addr;
                  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                  proxy_set_header X-Forwarded-Proto $scheme;
                  proxy_set_header X-Forwarded-Protocol $scheme;
                  proxy_set_header X-Forwarded-Host $http_host;

                  proxy_buffering off;
                '';
              };

              # location block for /web - This is purely for aesthetics so /web/#!/ works instead of having to go to /web/index.html/#!/
              "= /web/" = {
                proxyPass = "http://${host}:${toString port}/web/index.html";
                extraConfig = ''
                  proxy_set_header Host $host;
                  proxy_set_header X-Real-IP $remote_addr;
                  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                  proxy_set_header X-Forwarded-Proto $scheme;
                  proxy_set_header X-Forwarded-Protocol $scheme;
                  proxy_set_header X-Forwarded-Host $http_host;
                '';
              };
              "/socket" = {
                proxyPass = "http://${host}:${toString port}";
                extraConfig = ''
                  proxy_http_version 1.1;
                  proxy_set_header Upgrade $http_upgrade;
                  proxy_set_header Connection "upgrade";
                  proxy_set_header Host $host;
                  proxy_set_header X-Real-IP $remote_addr;
                  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                  proxy_set_header X-Forwarded-Proto $scheme;
                  proxy_set_header X-Forwarded-Protocol $scheme;
                  proxy_set_header X-Forwarded-Host $http_host;
                '';
              };
            };

            extraConfig = ''
              client_max_body_size 20M;

              add_header X-Frame-Options "SAMEORIGIN";
              add_header X-XSS-Protection "1; mode=block";
              add_header X-Content-Type-Options "nosniff";
              ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
              ${if !public then "deny all;" else ""}
            '';
          };
        };
      };
  };
}
