{ self, ... }: {
  flake = {
    nixosModules."track.krsnik.at" =
      let
        public = false;
        port = 50095;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."track.krsnik.at" = {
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
