{ config, ... }: {
  flake = {
    nixosModules."plex.krsnik.at" =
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
        port = 32400;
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
        ) config.services.nginx.virtualHosts."plex.krsnik.at".listen;

        security.acme = lib.mkIf public {
          acceptTerms = true;
          defaults.email = "red.acme@krsnik.at";
        };

        services.nginx = {
          enable = true;

          virtualHosts."plex.krsnik.at" = {
            inherit listen;

            forceSSL = public;
            enableACME = public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              recommendedProxySettings = true;
            };

            extraConfig = ''
              gzip on;
              gzip_vary on;
              gzip_min_length 1000;
              gzip_proxied any;
              gzip_types text/plain text/css text/xml application/xml text/javascript application/x-javascript image/svg+xml;
              gzip_disable "MSIE [1-6]\.";

              # Forward real ip and host to Plex
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
              # When using ngx_http_realip_module change $proxy_add_x_forwarded_for to '$http_x_forwarded_for,$realip_remote_addr'
              proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
              proxy_set_header X-Forwarded-Proto $scheme;
              proxy_set_header Sec-WebSocket-Extensions $http_sec_websocket_extensions;
              proxy_set_header Sec-WebSocket-Key $http_sec_websocket_key;
              proxy_set_header Sec-WebSocket-Version $http_sec_websocket_version;

              # Websockets
              proxy_http_version 1.1;
              proxy_set_header Upgrade $http_upgrade;
              proxy_set_header Connection "Upgrade";

              # Buffering off send to the client as soon as the data is received from Plex.
              proxy_redirect off;
              proxy_buffering off;

              ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
              ${if !public then "deny all;" else ""}
            '';
          };
        };
      };
  };
}
