{ self, ... }: {
  flake = {
    nixosModules."dmarc.krsnik.at" =
      let
        public = false;
        port = 50085;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."dmarc.krsnik.at" = {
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
