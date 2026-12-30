{ inputs, self, ... }:
let
  subdomain = "mail";
  domain = "krsnik.at";
in
{
  flake = {
    # The mailserver at home: mailboxes, accounts, spam filter and DKIM keys (the `mail` sandbox runs it).
    # Mail comes in and goes out through the relay on the vps (nixosModules.mail-relay), which has the static IP.
    nixosModules.mailserver =
      {
        config,
        lib,
        options,
        ...
      }:
      let
        relay = self.inventory.vps.tailnetIp;
        relayConfig = (self.lib.configOf "vps").mail-relay;
        defaultMailboxes = options.mailserver.mailboxes.default;
      in
      {
        imports = [
          inputs.mailserver.nixosModules.default
          self.nixosModules.firewall-from
          self.nixosModules.monitored
        ];

        # Every mail account's password hash is the secret "mailserver/<address>/hashedPassword".
        options.mailserver.accounts = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule (
              { name, ... }: {
                hashedPasswordFile = lib.mkDefault config.sops.secrets."mailserver/${name}/hashedPassword".path;
              }
            )
          );
        };

        config = {
          warnings =
            lib.optional
              (lib.any (mailbox: mailbox.special_use or "" == "\\Archive") (lib.attrValues defaultMailboxes))
              "nixos-mailserver now has an archive folder in the default of `mailserver.mailboxes`: check whether our own `Archive` in ${self.lib.relativePath __curPos.file} is still needed, and that both have the same name.";

          topology.self.services.mailserver = {
            name = "Mailserver";
            info = config.mailserver.fqdn;
          };

          # Uptime and certificate of what clients connect to.
          monitoring.probes = {
            submissions = {
              module = "tcp_tls";
              target = "${config.mailserver.fqdn}:465";
            };
            imaps = {
              module = "tcp_tls";
              target = "${config.mailserver.fqdn}:993";
            };
          };

          # The mailserver asserts a local caching, DNSSEC-validating resolver.
          services.unbound.enable = true;
          # The microVMs' default resolver, which would be used instead.
          services.resolved.enable = false;

          mailserver = {
            enable = true;

            stateVersion = 5;

            systemDomain = domain;

            fqdn = "${subdomain}.${domain}";

            # Port 25 only for the relay, below.
            openFirewall = false;

            # The relay takes 1 MiB less from outside (20 MiB) and 1 MiB more from here, for the headers added on the way.
            messageSizeLimit = 21 * 1024 * 1024;

            domains = [
              "krsnik.at"
              "krezzlu.com"
            ];

            # Reference the existing ACME configuration created by nginx
            x509.useACMEHost = config.mailserver.fqdn;

            srs = {
              enable = true;
              # Has a DKIM key of its own, so changing it takes a new record.
              domain = "srs.${subdomain}.${domain}";
            };

            dmarcReporting.enable = true;

            # A list of all accounts; each one's password hash is the secret `mailserver/<address>/hashedPassword`. To create the password hashes, use:
            # nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
            accounts = {
              "kristian@krsnik.at" = {
                aliases = [
                  "postmaster@krsnik.at"
                  "abuse@krsnik.at"
                  "gabriele@krsnik.at"
                  "@krsnik.at"

                  "postmaster@krezzlu.com"
                  "abuse@krezzlu.com"
                  "@krezzlu.com"
                ];
              };
              "truenas@krsnik.at" = { };
              "delta.kristian@krsnik.at" = { };
              "forgejo@krsnik.at" = { };
              "fritzbox@krsnik.at" = { };
              # Machine-generated reports (DMARC and SMTP TLS reports from one mailbox).
              # The aliases are the addresses published in the `_dmarc` and `_smtp._tls` records.
              "reports@krsnik.at" = {
                aliases = [
                  "dmarc@krsnik.at"
                  "dmarc@krezzlu.com"
                  "tlsrpt@krsnik.at"
                  "tlsrpt@krezzlu.com"
                ];
              };
              "passbolt@krsnik.at" = { };
              "alerts@krsnik.at" = { };
              "requests@krsnik.at" = { };
              "pds@krsnik.at" = { };
            };

            forwards = {
              "alerts@krsnik.at" = "kristian@krsnik.at";
              "truenas@krsnik.at" = "kristian@krsnik.at";
              "forgejo@krsnik.at" = "kristian@krsnik.at";
              "fritzbox@krsnik.at" = "kristian@krsnik.at";
              "passbolt@krsnik.at" = "kristian@krsnik.at";
              "requests@krsnik.at" = "kristian@krsnik.at";
              "pds@krsnik.at" = "kristian@krsnik.at";
            };

            listeners.manageSieve.enable = true;

            # Folder names on disk as they are, not in IMAP's modified UTF-7.
            useUTF8FolderNames = true;

            # Every account gets all folders; the default leaves out Trash.
            mailboxes = lib.mapAttrs (_: mailbox: mailbox // { auto = "subscribe"; }) (
              defaultMailboxes // { Archive.special_use = "\\Archive"; }
            );

            # Searches by Roundcube and mobile clients run here; without an index each one reads all mail from the NAS.
            fullTextSearch = {
              enable = true;
              languages = [
                "en"
                "de"
              ];
              # Without the default `stopwords`, which breaks some searches with more than one language.
              filters = [
                "normalizer-icu"
                "snowball"
              ];
              # Also find "Rechnung" in "Stromrechnung"; takes much more disk space.
              substringSearch = true;
            };
          };

          # Everything leaves through the relay: only its address has the PTR record and may send for the domains (SPF).
          services.postfix.settings.main = {
            relayhost = [ "[${relay}]:${toString relayConfig.submitPort}" ];
            # The relay is the only server this one contacts, so after an outage it can be asked every minute.
            queue_run_delay = "1m";
            minimal_backoff_time = "1m";
            maximal_backoff_time = "1m";
          };
          # The TLS policies of the recipients' servers (DANE, MTA-STS) are the relay's to check.
          services.postfix-tlspol.enable = lib.mkForce false;

          # The relay has accepted the mail, so refusing it here could only bounce it, often to a forged sender:
          # what scored high enough for a refusal goes to Junk like other spam.
          services.rspamd.locals = {
            "actions.conf".text = ''
              reject = null;
              greylist = null;
            '';
            "greylist.conf".text = "enabled = false;";
            # A mail with this test string would always be refused.
            "options.inc".text = ''gtube_patterns = "disable";'';
            # SPF, DMARC and the blocklists look at the server that delivered to the relay (from its Received header), not at the relay.
            "external_relay.conf".text = ''
              enabled = true;
              rules {
                MAIL_RELAY {
                  strategy = "ip_map";
                  ip_map = [ "${relay}" ];
                }
              }
            '';
          };

          networking.firewall = {
            allowedTCPPorts = with config.mailserver.listeners; [
              submissions.port
              imaps.port
              manageSieve.port
              443
            ];
            allowedTCPPortsFrom.${relay} = [ 25 ];
          };

          # The certificate over HTTP-01: homebase's vhost for the name passes the challenge on (hypervisor/services/mail.nix).
          services.nginx = {
            enable = true;
            virtualHosts.${config.mailserver.fqdn}.enableACME = true;
          };
          security.acme = {
            acceptTerms = true;
            defaults.email = "acme@${domain}";
          };
        };
      };

    nixosModules.blocky = {
      # On the LAN and in the tailnet clients reach the VM directly, not through homebase.
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.mail.ip;
    };
  };
}
