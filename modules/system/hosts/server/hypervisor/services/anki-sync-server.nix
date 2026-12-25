{ self, ... }: {
  flake = {
    nixosModules.anki-sync-server = self.lib.sandbox "anki-sync-server" (
      { guest, ... }: {
        # nix-topology's name for it, also its vhost's.
        topology.service = "anki";

        expose.anki = {
          port = 27701;
          public = true;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:40d8e51a-a8b1-43ae-82db-164599a61877";
        persist.volume = {
          uuid = "44b64997-1ddc-41a7-addd-dde89f0b85a1";
          mountPoint = guest.services.anki-sync-server.baseDirectory;
          services = [ "anki-sync-server" ];
        };

        secrets.entries."users/kristian/password".owner = guest.users.users.anki-sync.name;

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          {
            users = {
              users.anki-sync = {
                isSystemUser = true;
                description = "Anki Sync Server user";
                group = config.users.groups.anki-sync.name;
              };

              groups.anki-sync = { };
            };

            systemd.services.anki-sync-server.serviceConfig = {
              DynamicUser = lib.mkForce false;
              User = config.users.users.anki-sync.name;
            };

            services.anki-sync-server = {
              enable = true;
              port = sandbox.expose.anki.port;
              address = "::";
              baseDirectory = "/var/lib/anki-sync-server";

              users = [
                rec {
                  username = "kristian";
                  passwordFile = config.sops.secrets."users/${username}/password".path;
                }
              ];
            };
          };
      }
    );
  };
}
