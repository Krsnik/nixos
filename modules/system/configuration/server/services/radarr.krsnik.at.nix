{ self, ... }: {
  flake = {
    nixosModules."radarr.krsnik.at" =
      let
        public = false;
        port = 30025;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."radarr.krsnik.at" = {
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
