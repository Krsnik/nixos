{ self, ... }: {
  flake = {
    nixosModules.radarr = self.lib.sandbox "radarr" (
      { guest, ... }: {
        topology.name = "Radarr";

        vm = {
          memorySize = 1024;
          memoryPriority = "low";
        };

        # Reached only through the reverse proxy: the other apps use the domain too.
        expose.radarr = {
          port = 7878;
          websockets = true;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:d1a08dc1-71a7-43a9-a730-1115ffdf9002";
        persist.volume = {
          uuid = "c09d64a8-62cd-4705-9e93-12c4dd62929e";
          mountPoint = guest.services.radarr.dataDir;
          services = [ "radarr" ];
        };

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          let
            inherit (sandbox.expose.radarr) port;
          in
          {
            imports = [
              self.nixosModules.monitoring-exportarr
              self.nixosModules.media-group
            ];

            # Imports hardlink qbittorrent's files, which radarr may read but not write: the default 1 only allows linking
            # files the caller owns or can write. This VM runs nothing else, so its boundary replaces that protection.
            boot.kernel.sysctl."fs.protected_hardlinks" = 0;

            # Literal user name: deriving it from services.radarr would recurse.
            users.users.radarr = {
              isSystemUser = true;
              uid = lib.mkForce self.inventory.ids.radarr.uid;
            };

            services.radarr = {
              enable = true;
              # The library's group: Jellyfin reads through it, and it is how radarr reads the downloads.
              group = "media";
              settings.server.port = port;
            };

            monitoring.exportarr = {
              app = "radarr";
              url = "http://127.0.0.1:${toString port}";
              configFile = "${config.services.radarr.dataDir}/config.xml";
            };

            # No world-readable files on the shared volume.
            systemd.services.radarr.serviceConfig.UMask = lib.mkForce "0027";

            # The whole media volume as one mount: hardlinks don't cross mounts.
            shared-volumes.mounts."/data" = {
              volume = "managed";
              services = [ "radarr" ];
            };
          };
      }
    );
  };
}
