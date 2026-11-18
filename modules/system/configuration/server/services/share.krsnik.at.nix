{ self, ... }: {
  flake = {
    nixosModules."share.krsnik.at" =
      let
        public = false;
        port = 50086;
        host = self.inventory.hypervisor.ip;
      in
      {
        services.nginx = {
          enable = true;

          virtualHosts."share.krsnik.at" = {
            inherit public;

            locations."/" = {
              proxyPass = "http://${host}:${toString port}";
              recommendedProxySettings = true;
            };

            extraConfig = ''
              client_max_body_size 0M;
            '';
          };
        };
      };
  };
}
