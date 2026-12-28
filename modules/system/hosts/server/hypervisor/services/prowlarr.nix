{ self, ... }: {
  flake = {
    nixosModules.prowlarr = self.lib.sandbox "prowlarr" (
      { guest, ... }: {
        topology.name = "Prowlarr";

        vm = {
          memorySize = 1024;
          memoryPriority = "low";
        };
        vpnGateway = "vpn-gateway";

        # Reached only through the reverse proxy: the other apps use the domain too.
        expose.prowlarr = {
          port = 9696;
          websockets = true;
          # Radarr and Sonarr search through here. A search through FlareSolverr takes longer than nginx's default 60s,
          # and every 504 counts as a failure of the indexer, which they then disable for a while.
          vhost.locations."/".extraConfig = "proxy_read_timeout 120s;";
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:b0aff4b7-06a1-4fbd-9c7c-fe26f766ebd4";
        persist.volume = {
          uuid = "9a1b3871-ed01-4175-93b8-a9824b8cb609";
          mountPoint = guest.services.prowlarr.dataDir;
          services = [ "prowlarr" ];
        };

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          let
            inherit (sandbox.expose.prowlarr) port;
          in
          {
            imports = [ self.nixosModules.monitoring-exportarr ];

            # A fixed user instead of upstream's DynamicUser: the state is on a persistent volume, while the IDs of a
            # dynamic user (and of one without a fixed uid, since the VM's root is ephemeral) can change between boots.
            users = {
              users.prowlarr = {
                isSystemUser = true;
                uid = self.inventory.ids.prowlarr.uid;
                group = "prowlarr";
              };
              groups.prowlarr.gid = self.inventory.ids.prowlarr.uid;
            };

            systemd.services.prowlarr.serviceConfig = {
              DynamicUser = lib.mkForce false;
              User = "prowlarr";
              Group = "prowlarr";
            };

            services.prowlarr = {
              enable = true;
              settings.server.port = port;
            };

            monitoring.exportarr = {
              app = "prowlarr";
              url = "http://127.0.0.1:${toString port}";
              configFile = "${config.services.prowlarr.dataDir}/config.xml";
            };
          };
      }
    );
  };
}
