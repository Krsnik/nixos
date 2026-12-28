{ self, ... }: {
  flake = {
    # The AT Protocol's Personal Data Server: it holds the accounts the protocol's apps sign in to (docs/services/atproto.md).
    nixosModules.pds = self.lib.sandbox "pds" (
      { guest, ... }: {
        topology.name = "AT Protocol PDS";

        vm.memorySize = 1024;

        # The name is in the account's public identity (its DID document), so changing it means migrating the account.
        expose.pds = {
          port = 3000;
          public = true;
          # Relays subscribe to the account's changes.
          websockets = true;
          vhost = {
            # The apps are public websites, and browsers keep those from reaching a private address (Local Network Access).
            lanRecord = false;
            locations."/".extraConfig = "proxy_read_timeout 1h;";
            extraConfig = "client_max_body_size ${guest.services.bluesky-pds.settings.PDS_BLOB_UPLOAD_LIMIT};";
          };
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:a646225e-a1af-45f8-a12b-af3ec57f3e02";
        persist.volume = {
          uuid = "cb747999-baa0-4cef-98bc-0bc53748b0d0";
          mountPoint = guest.services.bluesky-pds.settings.PDS_DATA_DIRECTORY;
          services = [ "bluesky-pds" ];
        };

        secrets.entries = {
          "jwt-secret".random = true;
          "admin-password".random = true;
          # Signs changes to the accounts' identities: never replace it once an account exists.
          "plc-rotation-key".random = true;
          # Random, so it needs no escaping in the URL below. Its hash is the mail account's.
          "mailer/password".random = true;
        };

        nixos =
          { config, sandbox, ... }:
          let
            web = sandbox.expose.pds;
            inherit (config.sops) placeholder;
          in
          {
            sops.templates.pds = {
              content = ''
                PDS_JWT_SECRET=${placeholder."jwt-secret"}
                PDS_ADMIN_PASSWORD=${placeholder."admin-password"}
                PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX=${placeholder."plc-rotation-key"}
                PDS_EMAIL_SMTP_URL=smtps://pds%40krsnik.at:${placeholder."mailer/password"}@${(self.lib.configOf "mail").mailserver.fqdn}:465/
              '';
              restartUnits = [ "bluesky-pds.service" ];
            };

            services.bluesky-pds = {
              enable = true;
              pdsadmin.enable = true;

              settings = {
                PDS_HOSTNAME = web.fqdn;
                PDS_PORT = web.port;
                # Confirmations, password resets and the codes for moving the account elsewhere.
                PDS_EMAIL_FROM_ADDRESS = "pds@krsnik.at";
              };

              environmentFiles = [ config.sops.templates.pds.path ];
            };
          };

        # The domains the account can use as its handle, one at a time (docs/services/atproto.md).
        host =
          { lib, ... }:
          {
            dns.zones = lib.genAttrs [ "krezzlu.com" "krsnik.at" ] (_: {
              _atproto.TXT.values = [ "did=did:plc:u3bgncxjgcifscg53lwhfzox" ];
            });
          };
      }
    );

    # The app most people use the account with; the lists block its events.bsky.app.
    nixosModules.blocky.blocky.allowlist = [ "*.bsky.app" ];
  };
}
