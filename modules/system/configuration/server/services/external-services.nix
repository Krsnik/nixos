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
              cleanuparr = {
                node = "nas";
                port = 50011;
              };
              flaresolverr = {
                node = "nas";
                port = 8191;
              };
              # Uploads (chapters, covers) need more than nginx's default 1M.
              manga = {
                node = "nas";
                port = 9456;
                public = true;
                extraConfig = "client_max_body_size 512M;";
              };
              "manga.nadja" = {
                node = "nas";
                port = 9457;
                public = true;
                extraConfig = "client_max_body_size 512M;";
              };
              mail-reports = {
                node = "nas";
                port = 50085;
              };
              prowlarr = {
                node = "nas";
                port = 9696;
              };
              qbittorrent = {
                node = "nas";
                port = 6011;
              };
              radarr = {
                node = "nas";
                port = 30025;
              };
              sonarr = {
                node = "nas";
                port = 30027;
              };
              syncthing = {
                node = "nas";
                port = 20910;
              };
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
