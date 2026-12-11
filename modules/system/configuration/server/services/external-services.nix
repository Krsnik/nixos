{ self, ... }: {
  flake = {
    # Services this flake doesn't configure (e.g. TrueNAS apps), served by homebase's reverse proxy as `<name>.krsnik.at`,
    # private (LAN and tailnet only) unless `public = true`, which also publishes the name (dynamic DNS).
    # Services that need more than a plain proxy (and `extraConfig` in its location) keep their own file next to this one.
    nixosModules.external-services = { lib, ... }: {
      services.nginx = {
        enable = true;

        virtualHosts =
          lib.mapAttrs'
            (
              name:
              {
                node,
                port,
                public ? false,
                extraConfig ? "",
              }:
              lib.nameValuePair "${name}.krsnik.at" {
                inherit public;

                locations."/" = {
                  proxyPass = "http://${self.inventory.${node}.ip}:${toString port}";
                  recommendedProxySettings = true;
                  inherit extraConfig;
                };
              }
            )
            {
              track = {
                node = "nas";
                port = 50095;
                public = true;
              };
            };
      };
    };
  };
}
