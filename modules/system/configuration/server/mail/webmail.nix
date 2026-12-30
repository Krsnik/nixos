{ self, ... }: {
  flake = {
    nixosModules.webmail =
      {
        config,
        lib,
        pkgs,
        sandbox,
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
              'discovery_url' => 'https://${sandbox.expose.cal.fqdn}/',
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
        # Roundcube's database (address books, identities, settings) as a dump: copying a running PostgreSQL's files gives no consistent copy.
        services.postgresqlBackup = {
          enable = true;
          databases = [ config.services.roundcube.database.dbname ];
          startAt = "*-*-* 02:50:00";
        };

        topology.self.services.roundcube = {
          name = "Roundcube";
          info = "Webmail";
        };

        services.roundcube = {
          enable = true;
          hostName = config.mailserver.fqdn;
          package = pkgs.roundcube.withPlugins (_: [ carddav ]);
          extraConfig = ''
            // Always https for the browser, also where homebase's reverse proxy terminates it.
            $config['use_https'] = true;
            $config['proxy_whitelist'] = ['${self.inventory.homebase.ip}'];
            $config['imap_host'] = "ssl://${config.mailserver.fqdn}";
            $config['smtp_host'] = "ssl://${config.mailserver.fqdn}";
            $config['smtp_user'] = "%u";
            $config['smtp_pass'] = "%p";
            $config['plugins'] = [
              ${if config.mailserver.listeners.manageSieve.enable then "'managesieve'," else ""}
              'archive', // Finds its folder by the mailserver's \Archive mark.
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

        # The mailserver's name and certificate: in the LAN and the tailnet browsers connect here directly (nixosModules.blocky).
        # From outside they come through homebase, over plain http; port 80 is open to homebase only (expose.webmail).
        services.nginx.virtualHosts.${config.services.roundcube.hostName} = {
          forceSSL = false;
          addSSL = true;
        };
      };
  };
}
