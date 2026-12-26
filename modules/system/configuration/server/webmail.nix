{ self, ... }: {
  flake = {
    nixosModules.webmail =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        # Radicale's users are the mail accounts with the same passwords, so the address books sign in with the
        # Roundcube login (%u, %p) and are found by discovery. The plugin only reads config.inc.php next to itself.
        carddav = pkgs.runCommand "roundcube-plugin-carddav-configured" { } ''
          cp -r --no-preserve=mode ${pkgs.roundcubePlugins.carddav} $out
          cp ${pkgs.writeText "config.inc.php" ''
            <?php
            $prefs['radicale'] = [
              'accountname' => 'Contacts',
              'discovery_url' => 'https://cal.${config.mailserver.systemDomain}/',
              'username' => '%u',
              'password' => '%p',
              // Each address book under the name it has in Radicale, the same as on the phone.
              'name' => '%N',
              'active' => true,
              // A sync is a cheap sync-token request to Radicale on the same host, made when an address book is used
              // and the last one is older than this.
              'refresh_time' => '00:01:00',
              'fixed' => ['accountname', 'discovery_url', 'username', 'password', 'name'],
            ];
            // New contacts go here instead of Roundcube's own "Personal Addresses". This needs exactly one
            // address book in the preset; with several, add 'matchname' => '/<name>/' to pick one.
            $prefs['_GLOBAL']['default_addressbook'] = ['preset' => 'radicale'];
          ''} $out/plugins/carddav/config.inc.php
        '';
      in
      {
        imports = [
          self.nixosModules.backup-source
          self.nixosModules.impermanent-root
        ];

        # The live database (the backup is its dump) and roundcube's own state (its DES key: without it, stored passwords are lost).
        impermanent-root.directories = [
          {
            directory = "/var/lib/postgresql";
            user = "postgres";
            group = "postgres";
            mode = "0750";
          }
          {
            directory = "/var/lib/roundcube";
            user = "roundcube";
            group = "roundcube";
            mode = "0700";
          }
          # The nightly dump the backup VM pulls.
          {
            directory = config.services.postgresqlBackup.location;
            user = "postgres";
            group = "root";
            mode = "0700";
          }
        ];

        # Roundcube's database (address books, identities, settings) as a dump: copying a running PostgreSQL's files gives no consistent copy.
        # Before the backup VM pulls at 03:00.
        services.postgresqlBackup = {
          enable = true;
          databases = [ config.services.roundcube.database.dbname ];
          startAt = "*-*-* 02:50:00";
        };
        backup-source.paths.roundcube = config.services.postgresqlBackup.location;

        topology.self.services.roundcube = {
          name = "Roundcube";
          info = "Webmail";
        };

        services.roundcube = {
          enable = true;
          # this is the url of the vhost, not necessarily the same as the fqdn of
          # the mailserver
          hostName = config.mailserver.fqdn;
          package = pkgs.roundcube.withPlugins (_: [ carddav ]);
          extraConfig = ''
            $config['imap_host'] = "ssl://${config.mailserver.fqdn}";
            $config['smtp_host'] = "ssl://${config.mailserver.fqdn}";
            $config['smtp_user'] = "%u";
            $config['smtp_pass'] = "%p";
            $config['plugins'] = [
              ${if config.mailserver.listeners.manageSieve.enable then "'managesieve'," else ""}
              'carddav',
            ];
          ''
          + lib.optionalString config.mailserver.listeners.manageSieve.enable ''
            $config['managesieve_host'] = "${
              if config.mailserver.listeners.manageSieve.ssl then "ssl" else "tls"
            }://${config.mailserver.fqdn}";
            $config['managesieve_port'] = ${toString config.mailserver.listeners.manageSieve.port};
          '';
        };

        services.nginx.enable = true;

        networking.firewall.allowedTCPPorts = [
          80
          443
        ];
      };
  };
}
