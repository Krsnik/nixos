{ self, ... }: {
  flake = {
    nixosModules."cleanuparr.krsnik.at" =
      let
        public = false;
        port = 50011;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."cleanuparr.krsnik.at" = {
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
