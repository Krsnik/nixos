{ inputs, self, ... }:
let
  subdomain = "mail";
  domain = "krsnik.at";
in
{
  flake = {
    nixosModules.mailserver =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        fqdn = config.mailserver.fqdn;
        ip = self.inventory.${config.networking.hostName}.ip;

        # MTA-STS (RFC 8461), the same for every domain. The RFC's ABNF uses CRLF line endings.
        mtaStsPolicy = lib.concatMapStrings (line: line + "\r\n") [
          "version: STSv1"
          "mode: enforce"
          "mx: ${fqdn}"
          "max_age: 86400"
        ];
      in
      {
        topology.self.services.mailserver = {
          name = "Mailserver";
          info = fqdn;
        };

        imports = [
          inputs.mailserver.nixosModules.default
          self.nixosModules.dns-zones
          self.nixosModules.vps-secrets
          self.nixosModules.mailserver-dane
          self.nixosModules.monitored
          self.nixosModules.backup-source
          self.nixosModules.impermanent-root
        ];

        # The mail (each user's sieve scripts live in their Dovecot home within it) and the DKIM keys, whose public halves are pinned in DNS.
        # The queue is gone within minutes, rspamd relearns, certificates are reissued.
        backup-source.paths = {
          vmail = config.mailserver.storage.path;
          dkim = config.mailserver.dkim.keyDirectory;
        };

        # The mail and the DKIM keys (also backed up), the queue (mail not delivered yet),
        # the SRS secret (bounces to forwarded mail are verified against it),
        # rspamd's learned state and its redis, Dovecot's, the certificates, the DH parameters and unbound's trust anchor (both regenerated, at a cost).
        impermanent-root.directories = [
          {
            directory = config.mailserver.storage.path;
            user = config.mailserver.storage.owner;
            group = config.mailserver.storage.group;
            mode = "0700";
          }
          {
            directory = config.mailserver.dkim.keyDirectory;
            user = "rspamd";
            group = "rspamd";
            mode = "0755";
          }
          "/var/lib/postfix"
          {
            directory = "/var/lib/postsrsd";
            user = "postsrsd";
            group = "postsrsd";
            mode = "0750";
          }
          {
            directory = "/var/lib/rspamd";
            user = "rspamd";
            group = "rspamd";
            mode = "0700";
          }
          {
            directory = "/var/lib/redis-rspamd";
            user = "redis-rspamd";
            group = "redis-rspamd";
            mode = "0700";
          }
          "/var/lib/dovecot"
          {
            directory = "/var/lib/acme";
            user = "acme";
            group = "acme";
            mode = "0755";
          }
          "/var/lib/dhparams"
          {
            directory = "/var/lib/unbound";
            user = "unbound";
            group = "unbound";
            mode = "0755";
          }
        ];

        # Uptime and certificate of what clients connect to (port 25 is often blocked on the way out of a home line).
        monitoring.probes = {
          submissions = {
            module = "tcp_tls";
            target = "${fqdn}:465";
          };
          imaps = {
            module = "tcp_tls";
            target = "${fqdn}:993";
          };
        };

        # The mailserver asserts a local caching, DNSSEC-validating resolver (needed for DANE).
        services.unbound.enable = true;

        mailserver = {
          enable = true;

          stateVersion = 5;

          systemDomain = domain;

          fqdn = "${subdomain}.${domain}";

          domains = [
            "krsnik.at"
            "krezzlu.com"
          ];

          # Reference the existing ACME configuration created by nginx
          x509.useACMEHost = config.mailserver.fqdn;

          srs = {
            enable = true;
            domain = "srs.${subdomain}.${domain}";
          };

          dmarcReporting.enable = true;

          # A list of all accounts; vps-secrets gives each one its password hash. To create the password hashes, use:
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
          };

          forwards = {
            "alerts@krsnik.at" = "kristian@krsnik.at";
            "truenas@krsnik.at" = "kristian@krsnik.at";
            "forgejo@krsnik.at" = "kristian@krsnik.at";
            "fritzbox@krsnik.at" = "kristian@krsnik.at";
            "passbolt@krsnik.at" = "kristian@krsnik.at";
            "requests@krsnik.at" = "kristian@krsnik.at";
          };

          listeners.manageSieve.enable = true;
        };

        # Enable ACME HTTP-01 challenge with nginx
        services.nginx = {
          enable = true;
          virtualHosts = {
            ${config.mailserver.fqdn}.enableACME = true;
          }
          # Senders fetch the MTA-STS policy for each domain and then require valid TLS to the listed MX.
          # The `mta-sts.<domain>` A records must exist before deploying, or the certificate can't be issued.
          // lib.genAttrs (map (domain: "mta-sts.${domain}") config.mailserver.domains) (_: {
            enableACME = true;
            forceSSL = true;
            locations."= /.well-known/mta-sts.txt".alias = pkgs.writeText "mta-sts.txt" mtaStsPolicy;
          });
        };

        # The DNS records of the mailserver and every mail domain, see docs/mailserver.md.
        # The DKIM keys are generated on the server; the host module publishes them.
        dns.zones = lib.mkMerge (
          [
            {
              ${domain} = {
                ${subdomain} = {
                  A.values = [ ip ];
                  # HELO SPF record: SPF for the server's own name (HELO, bounces with an empty sender).
                  TXT.values = [ "v=spf1 a -all" ];
                };
                # SRS: forwarded mail is sent from this domain (its DKIM key is published by the host module).
                "srs.${subdomain}" = {
                  MX.values = [
                    {
                      preference = 10;
                      exchange = "${fqdn}.";
                    }
                  ];
                  TXT.values = [ "v=spf1 mx -all" ];
                };
                # DANE, see nixosModules.mailserver-dane.
                "_25._tcp.${subdomain}" = lib.mkIf (config.mailserver-dane.tlsa != [ ]) {
                  TLSA.values = config.mailserver-dane.tlsa;
                };
                # Relaxed SPF alignment, as on the live record.
                "_dmarc.srs.${subdomain}".TXT.values = [
                  "v=DMARC1; p=reject; aspf=r; adkim=s; rua=mailto:dmarc@${domain}; ruf=mailto:dmarc@${domain}; fo=1"
                ];
              };
            }
          ]
          ++ map (mailDomain: {
            ${mailDomain} = {
              "@" = {
                MX.values = [
                  {
                    preference = 10;
                    exchange = "${fqdn}.";
                  }
                ];
                TXT.values = [ "v=spf1 mx -all" ];
              };
              _dmarc.TXT.values = [
                "v=DMARC1; p=reject; sp=reject; aspf=s; adkim=s; rua=mailto:dmarc@${mailDomain}; ruf=mailto:dmarc@${mailDomain}; fo=1"
              ];
              "_smtp._tls".TXT.values = [ "v=TLSRPTv1; rua=mailto:tlsrpt@${mailDomain}" ];
              mta-sts.A.values = [ ip ];
              # The id tells senders the policy changed, so it is derived from the policy.
              _mta-sts.TXT.values = [
                "v=STSv1; id=${builtins.substring 0 20 (builtins.hashString "sha256" mtaStsPolicy)}"
              ];
            }
            # Autodiscovery (RFC 6186) for the enabled listeners: 465 and 993; STARTTLS (587, 143) is off, per RFC 8314.
            // lib.concatMapAttrs (
              service: listener:
              lib.optionalAttrs listener.enable {
                "_${service}._tcp".SRV.values = [
                  {
                    priority = 5;
                    weight = 0;
                    inherit (listener) port;
                    target = "${fqdn}.";
                  }
                ];
              }
            ) (lib.getAttrs [ "imaps" "imap" "submissions" "submission" ] config.mailserver.listeners);
          }) config.mailserver.domains
        );

        security.acme = {
          acceptTerms = true;
          defaults.email = "acme@krsnik.at";
        };

        networking.firewall.allowedTCPPorts = builtins.map (
          x: x.port
        ) config.services.nginx.virtualHosts."${config.mailserver.fqdn}".listen;
      };

    nixosModules.vps-secrets = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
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

      config.sops = {
        useSystemdActivation = true;
        defaultSopsFile = self.lib.rootPath "secrets/hosts/vps.sops.yaml";
        secrets = lib.mapAttrs' (
          address: _: lib.nameValuePair "mailserver/${address}/hashedPassword" { }
        ) config.mailserver.accounts;
      };
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.vps.ip;
    };
  };
}
