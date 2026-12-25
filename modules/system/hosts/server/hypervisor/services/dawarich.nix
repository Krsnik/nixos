{ self, ... }: {
  flake = {
    # Dawarich with its PostGIS database and Redis in the VM (the module's createLocally).
    nixosModules.dawarich = self.lib.sandbox "dawarich" (
      { guest, ... }: {
        topology.name = "Dawarich";

        vm = {
          vcpu = 2;
          memorySize = 2560;
        };

        expose.track = {
          port = 3000;
          public = true;
          # Live map updates (Action Cable).
          websockets = true;
          # Imports (e.g. Google Takeout) are uploaded through the web UI.
          vhost.extraConfig = ''
            client_max_body_size 0;
          '';
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:b0b8994a-7832-483d-8d0c-3047d0d44ca1";
        persist.volume = {
          uuid = "2ce35315-862d-4eb4-96be-52931affd526";
          # The module's fixed state directory (secrets, watched imports, storage).
          mountPoint = "/var/lib/dawarich";
          services = [
            "dawarich-init-credentials"
            "dawarich-init-db"
            "dawarich-web"
          ]
          ++ map (name: "dawarich-sidekiq-${name}") (
            builtins.attrNames guest.services.dawarich.sidekiqProcesses
          );
          # PostgreSQL lives below it on the same volume.
          postgresql = true;
          directories = {
            # The mount point's owner once mounted.
            "." = {
              user = "dawarich";
              mode = "0750";
            };
            imports = {
              user = "dawarich";
              mode = "0750";
            };
            # The bind mount's source, so an empty volume works.
            postgresql.user = "postgres";
          };
        };

        nixos =
          {
            config,
            sandbox,
            ...
          }:
          let
            web = sandbox.expose.track;
          in
          {

            services.dawarich = {
              enable = true;
              localDomain = web.fqdn;
              # homebase proxies to puma directly; it serves public/ itself (public_file_server).
              configureNginx = false;
              webPort = web.port;
            };
          };
      }
    );
  };
}
