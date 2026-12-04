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
        imports = [
          inputs.mailserver.nixosModules.default
          self.nixosModules.dns-zones
          self.nixosModules.vps-secrets
          self.nixosModules.mailserver-dane
        ];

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

          # A list of all accounts. To create the password hashes, use:
          # nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
          accounts = {
            "kristian@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/kristian@krsnik.at/hashedPassword".path;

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

            "truenas@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/truenas@krsnik.at/hashedPassword".path;
            };

            "delta.kristian@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/delta.kristian@krsnik.at/hashedPassword".path;
            };

            "forgejo@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/forgejo@krsnik.at/hashedPassword".path;
            };

            "fritzbox@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/fritzbox@krsnik.at/hashedPassword".path;
            };

            # Machine-generated reports (DMARC and SMTP TLS reports from one mailbox).
            # The aliases are the addresses published in the `_dmarc` and `_smtp._tls` records.
            "reports@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/reports@krsnik.at/hashedPassword".path;

              aliases = [
                "dmarc@krsnik.at"
                "dmarc@krezzlu.com"
                "tlsrpt@krsnik.at"
                "tlsrpt@krezzlu.com"
              ];
            };

            "passbolt@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/passbolt@krsnik.at/hashedPassword".path;
            };

            "share@krsnik.at" = {
              hashedPasswordFile = config.sops.secrets."mailserver/share@krsnik.at/hashedPassword".path;
            };
          };

          forwards = {
            "truenas@krsnik.at" = "kristian@krsnik.at";
            "forgejo@krsnik.at" = "kristian@krsnik.at";
            "fritzbox@krsnik.at" = "kristian@krsnik.at";
            "passbolt@krsnik.at" = "kristian@krsnik.at";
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

    nixosModules.vps-secrets = {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;
        defaultSopsFile = self.lib.rootPath "secrets/vps.sops.yaml";
        secrets = {
          "mailserver/kristian@krsnik.at/hashedPassword" = { };
          "mailserver/truenas@krsnik.at/hashedPassword" = { };
          "mailserver/delta.kristian@krsnik.at/hashedPassword" = { };
          "mailserver/forgejo@krsnik.at/hashedPassword" = { };
          "mailserver/fritzbox@krsnik.at/hashedPassword" = { };
          "mailserver/reports@krsnik.at/hashedPassword" = { };
          "mailserver/passbolt@krsnik.at/hashedPassword" = { };
          "mailserver/share@krsnik.at/hashedPassword" = { };
        };
      };
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.vps.ip;
    };
  };
}
