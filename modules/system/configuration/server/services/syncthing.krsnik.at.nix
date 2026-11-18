{ self, ... }: {
  flake = {
    nixosModules."syncthing.krsnik.at" =
      let
        public = false;
        port = 20910;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."syncthing.krsnik.at" = {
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
