{ config, ... }: {
  flake = {
    nixosModules."neko.krsnik.at" =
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
        port = 8080;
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
        ) config.services.nginx.virtualHosts."neko.krsnik.at".listen;

        networking.firewall.allowedUDPPortRanges = [
          {
            from = 52000;
            to = 52100;
          }
        ];

        security.acme = lib.mkIf public {
          acceptTerms = true;
          defaults.email = "red.acme@krsnik.at";
        };

        services.nginx = {
          enable = true;

          virtualHosts."neko.krsnik.at" = {
            inherit listen;

            forceSSL = public;
            enableACME = public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              extraConfig = ''
                proxy_http_version 1.1;
                proxy_set_header Upgrade $http_upgrade;
                proxy_set_header Connection "upgrade";
                proxy_read_timeout 86400;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $remote_addr;
                proxy_set_header X-Forwarded-Host $host;
                proxy_set_header X-Forwarded-Port $server_port;
                proxy_set_header X-Forwarded-Protocol $scheme;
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
