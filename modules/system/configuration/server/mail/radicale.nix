{ self, ... }: {
  flake = {
    # Calendars and address books, for the mail accounts (same passwords) and gabriele@. Part of the `mail` sandbox,
    # whose reverse proxy vhost (expose.cal) serves it.
    nixosModules.radicale =
      {
        config,
        lib,
        sandbox,
        ...
      }:
      {
        # Fixed IDs, the ones its files already have.
        users.users.radicale.uid = self.inventory.ids.radicale.uid;
        users.groups.radicale.gid = self.inventory.ids.radicale.gid;

        topology.self.services.radicale.info = "https://${sandbox.expose.cal.fqdn}";

        services.radicale = {
          enable = true;

          settings = {
            server.hosts = "0.0.0.0:${toString sandbox.expose.cal.port}";
            auth = {
              type = "htpasswd";
              htpasswd_filename = config.sops.templates.radicale-users.path;
              htpasswd_encryption = "bcrypt";
            };
          };
        };

        sops.templates.radicale-users = {
          content = lib.concatStringsSep "\n" (
            (map (mail: "${mail}:${config.sops.placeholder."mailserver/${mail}/hashedPassword"}") (
              lib.attrNames config.mailserver.accounts
            ))
            ++ [
              "gabriele@krsnik.at:${config.sops.placeholder."radicale/gabriele@krsnik.at/hashedPassword"}"
            ]
          );
          owner = config.services.radicale.user;
        };
      };
  };
}
