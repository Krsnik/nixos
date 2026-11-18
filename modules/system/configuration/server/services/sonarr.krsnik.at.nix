{ self, ... }: {
  flake = {
    nixosModules."sonarr.krsnik.at" =
      let
        public = false;
        port = 30027;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."sonarr.krsnik.at" = {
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
