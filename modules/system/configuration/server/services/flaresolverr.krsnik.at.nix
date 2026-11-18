{ self, ... }: {
  flake = {
    nixosModules."flaresolverr.krsnik.at" =
      let
        public = false;
        port = 8191;
        host = self.inventory.nas.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."flaresolverr.krsnik.at" = {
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
