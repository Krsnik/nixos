{ self, ... }: {
  flake = {
    nixosModules.sonarr = self.lib.sandbox "sonarr" (
      { guest, ... }: {
        topology.name = "Sonarr";

        vm = {
          memorySize = 1792;
          memoryPriority = "low";
        };

        # Reached only through the reverse proxy: the other apps use the domain too.
        expose.sonarr = {
          port = 8989;
          websockets = true;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:1f8fddeb-6715-489c-9bfd-64007e414b1e";
        persist.volume = {
          uuid = "d4ce06a4-a487-4df4-a8d6-5ec8b4fa2d78";
          mountPoint = guest.services.sonarr.dataDir;
          services = [ "sonarr" ];
        };

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          let
            inherit (sandbox.expose.sonarr) port;
          in
          {
            imports = [
              self.nixosModules.monitoring-exportarr
              self.nixosModules.media-group
            ];

            # Imports hardlink qbittorrent's files, which sonarr may read but not write: the default 1 only allows linking
            # files the caller owns or can write. This VM runs nothing else, so its boundary replaces that protection.
            boot.kernel.sysctl."fs.protected_hardlinks" = 0;

            # Literal user name: deriving it from services.sonarr would recurse.
            users.users.sonarr = {
              isSystemUser = true;
              uid = lib.mkForce self.inventory.ids.sonarr.uid;
            };

            services.sonarr = {
              enable = true;
              # The library's group: Jellyfin reads through it, and it is how sonarr reads the downloads.
              group = "media";
              settings.server.port = port;
            };

            monitoring.exportarr = {
              app = "sonarr";
              url = "http://127.0.0.1:${toString port}";
              configFile = "${config.services.sonarr.dataDir}/config.xml";
            };

            # No world-readable files on the shared volume.
            systemd.services.sonarr.serviceConfig.UMask = lib.mkForce "0027";

            # The whole media volume as one mount: hardlinks don't cross mounts.
            shared-volumes.mounts."/data" = {
              volume = "managed";
              services = [ "sonarr" ];
            };
          };
      }
    );
  };
}
