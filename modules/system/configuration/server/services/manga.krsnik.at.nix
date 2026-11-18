{ self, ... }: {
  flake = {
    nixosModules."manga.krsnik.at" =
      let
        public = true;
        port = 9456;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."manga.krsnik.at" = {
            inherit public;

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
          };
        };
      };
  };
}
