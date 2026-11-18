{ self, ... }: {
  flake = {
    nixosModules."prowlarr.krsnik.at" =
      let
        public = false;
        port = 9696;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."prowlarr.krsnik.at" = {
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
