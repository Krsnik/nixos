{ self, ... }: {
  flake = {
    nixosModules."qbittorrent.krsnik.at" =
      let
        public = false;
        port = 6011;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."qbittorrent.krsnik.at" = {
            inherit public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              recommendedProxySettings = true;
            };
          };
        };
      };
  };
}
