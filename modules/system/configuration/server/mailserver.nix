args@{ inputs, self, ... }:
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
      {
        imports = [
          inputs.mailserver.nixosModule
          args.config.flake.nixosModules.vps-secrets
        ];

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

          enableManageSieve = true;
        };

        # Enable ACME HTTP-01 challenge with nginx
        services.nginx = {
          enable = true;
          virtualHosts = {
            ${config.mailserver.fqdn}.enableACME = true;
          }
          # MTA-STS (RFC 8461): senders fetch this policy for each domain and then require valid TLS to the listed MX.
          # Inert until the domain publishes `_mta-sts` TXT. The `mta-sts.<domain>` A records must exist before
          # deploying, or the certificate can't be issued.
          // lib.genAttrs (map (domain: "mta-sts.${domain}") config.mailserver.domains) (_: {
            enableACME = true;
            forceSSL = true;
            locations."= /.well-known/mta-sts.txt".alias = pkgs.writeText "mta-sts.txt" (
              # The RFC's ABNF uses CRLF line endings.
              lib.concatMapStrings (line: line + "\r\n") [
                "version: STSv1"
                "mode: enforce"
                "mx: ${config.mailserver.fqdn}"
                "max_age: 86400"
              ]
            );
          });
        };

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
