{ self, ... }:
let
  subdomain = "mx";
  domain = "krsnik.at";
in
{
  flake = {
    # The public side of the mailserver, on the machine with the static IP and its PTR record: it is the MX, hands every mail on to
    # the mailserver at home (the `mail` sandbox) over the tailnet, and sends home's mail out. It keeps no mailboxes, accounts or DKIM keys.
    # simple-nixos-mailserver has no relay mode, so this is plain Postfix; the TLS settings are read from the mailserver's.
    #
    # No mail may get lost between the two (docs/mailserver.md, "Relay and mailserver"):
    # - while home is down, mail waits in the queue here for `queueLifetime`;
    # - once home is back, that mail is delivered within a minute (mail-home-flush);
    # - whatever home refuses stays in the queue too (soft_bounce) instead of bouncing, and PostfixMailDelayed reports it.
    nixosModules.mail-relay =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.mail-relay;
        home = self.lib.configOf "mail";
        fqdn = "${subdomain}.${domain}";
        srs = lib.removeSuffix ".${domain}" home.mailserver.srs.domain;
        ip = self.inventory.${config.networking.hostName}.ip;
        mib = 1024 * 1024;

        # MTA-STS (RFC 8461), the same for every domain. The RFC's ABNF uses CRLF line endings.
        mtaStsPolicy = lib.concatMapStrings (line: line + "\r\n") [
          "version: STSv1"
          "mode: enforce"
          "mx: ${fqdn}"
          "max_age: 86400"
        ];
      in
      {
        key = "mail-relay";

        imports = [
          self.nixosModules.dns-zones
          self.nixosModules.firewall-from
          self.nixosModules.mailserver-dane
          self.nixosModules.monitored
          self.nixosModules.impermanent-root
        ];

        options.mail-relay = {
          homeAddress = lib.mkOption {
            type = lib.types.str;
            default = self.inventory.mail.tailnetIp;
            defaultText = "inventory.mail.tailnetIp";
            description = "The mailserver at home: mail is handed to its port 25, and only it may send through this machine.";
          };
          submitPort = lib.mkOption {
            type = lib.types.port;
            default = 2525;
            description = "Where home hands over its outgoing mail; it may be relayed anywhere, unlike what arrives on port 25.";
          };
          domains = lib.mkOption {
            type = with lib.types; listOf str;
            default = home.mailserver.domains;
            defaultText = "the mailserver's domains";
            description = "The domains mail is accepted for, every address of them.";
          };
          queueLifetime = lib.mkOption {
            type = lib.types.str;
            default = "30d";
            description = "How long undelivered mail is kept. Postfix has one queue, so it also applies to home's outgoing mail.";
          };
        };

        config = {
          # A recipient unknown at home would be accepted here and then sit in the queue, so every address must exist there.
          assertions = map (mailDomain: {
            assertion = lib.any (account: lib.elem "@${mailDomain}" account.aliases) (
              lib.attrValues home.mailserver.accounts
            );
            message = "mail-relay: ${mailDomain} has no catch-all account (alias \"@${mailDomain}\"); without one the relay needs a list of valid recipients (relay_recipient_maps).";
          }) home.mailserver.domains;

          topology.self.services.mail-relay = {
            name = "Mail relay";
            info = fqdn;
            icon = "services.mailserver";
          };

          # The queue: mail accepted for home and not delivered yet.
          impermanent-root.directories = [
            "/var/lib/postfix"
            {
              directory = "/var/lib/acme";
              user = "acme";
              group = "acme";
              mode = "0755";
            }
            {
              directory = "/var/lib/unbound";
              user = "unbound";
              group = "unbound";
              mode = "0755";
            }
          ];

          # Over the tailnet: home connections block port 25 on the way out.
          monitoring.probes.smtp = {
            module = "tcp";
            target = "${config.monitoring.address}:25";
          };

          # DANE needs a DNSSEC-validating resolver.
          services.unbound.enable = true;
          # DANE and MTA-STS of the servers mail is sent to.
          services.postfix-tlspol.enable = true;

          services.postfix = {
            enable = true;
            settings.main =
              # The mailserver's TLS settings (simple-nixos-mailserver), all of them, so that new ones apply here too.
              # Not its certificate (set below) and the lookup of the recipients' TLS policies (postfix-tlspol sets it here; at home it is off).
              lib.filterAttrs (
                name: _: builtins.match "(smtpd?_)?tls_.*" name != null && name != "smtp_tls_policy_maps"
              ) home.services.postfix.settings.main
              // {
                myhostname = fqdn;
                mydestination = "";
                smtpd_banner = "${fqdn} ESMTP NO UCE";
                disable_vrfy_command = true;
                smtpd_tls_chain_files = [
                  "${config.security.acme.certs.${fqdn}.directory}/key.pem"
                  "${config.security.acme.certs.${fqdn}.directory}/fullchain.pem"
                ];

                relay_domains = cfg.domains;
                # Every address: the assertion above.
                relay_recipient_maps = "";
                relay_transport = "home:[${cfg.homeAddress}]:25";
                mynetworks = [
                  "127.0.0.0/8"
                  "${cfg.homeAddress}/32"
                ];
                # Port 25 relays for nobody, also not for home (that is submitPort's).
                smtpd_relay_restrictions = [ "reject_unauth_destination" ];

                maximal_queue_lifetime = cfg.queueLifetime;
                maximal_backoff_time = "15m";
                # Larger than home's, which signs its mail and adds headers; port 25 takes less, see below.
                message_size_limit = home.mailserver.messageSizeLimit + mib;
              };

            settings.master = {
              # Less than home accepts: the headers added on the way must not push a mail over its limit.
              smtp_inet.args = [
                "-o"
                "message_size_limit=${toString (home.mailserver.messageSizeLimit - mib)}"
              ];
              ${toString cfg.submitPort} = {
                type = "inet";
                private = false;
                command = "smtpd";
                args = [
                  "-o"
                  "smtpd_client_restrictions=permit_mynetworks,reject"
                  "-o"
                  "smtpd_relay_restrictions=permit_mynetworks,reject"
                ];
              };
              # A refusal by home (a mistake in its config) keeps the mail in the queue instead of bouncing it.
              # The tailnet encrypts and authenticates, so there is no TLS policy to look up.
              home = {
                command = "smtp";
                args = [
                  "-o"
                  "soft_bounce=yes"
                  "-o"
                  "smtp_tls_security_level=may"
                  "-o"
                  "smtp_tls_policy_maps="
                ];
              };
            };
          };

          systemd.services.postfix = {
            wants = [ "acme-${fqdn}.service" ];
            after = [ "acme-${fqdn}.service" ];
          };

          # Home is back: deliver what waited for it now, not at the next retry. Postfix's retry times hold for the whole queue,
          # so shorter ones would also knock at other people's servers all the time.
          # Only mail that couldn't reach home: what home answered (" said: ") waits for its next retry.
          systemd.services.mail-home-flush = {
            description = "Deliver the waiting mail as soon as home is reachable again";
            wantedBy = [ "multi-user.target" ];
            after = [ "postfix.service" ];
            path = [
              config.services.postfix.package
              pkgs.bash
              pkgs.jq
            ];
            serviceConfig = {
              Restart = "always";
              RestartSec = 30;
            };
            script = ''
              waiting() {
                postqueue -j | jq -r --argjson ours ${lib.escapeShellArg (builtins.toJSON cfg.domains)} '
                  .recipients[]
                  | select(.delay_reason // "" | . != "" and (contains(" said: ") | not))
                  | .address | split("@") | last
                  | select(. as $domain | any($ours[]; . as $our | $domain == $our or ($domain | endswith("." + $our))))
                ' | sort -u
              }
              # Its mailserver greets, not just the port answers.
              reachable() {
                timeout 10 bash -c 'exec 3<>/dev/tcp/${cfg.homeAddress}/25 && read -r greeting <&3 && [[ $greeting == 220* ]] && printf "QUIT\r\n" >&3' 2>/dev/null
              }

              while sleep 20; do
                domains=$(waiting) || continue
                if [ -n "$domains" ] && reachable; then
                  echo "home is reachable, delivering the waiting mail for" $domains
                  for domain in $domains; do postqueue -s "$domain" || true; done
                fi
              done
            '';
          };

          networking.firewall = {
            allowedTCPPorts = [
              25
              80
              443
            ];
            allowedTCPPortsFrom.${cfg.homeAddress} = [ cfg.submitPort ];
          };

          mailserver-dane = {
            inherit fqdn;
            postmaster = "postmaster@${domain}";
          };

          security.acme = {
            acceptTerms = true;
            defaults.email = "acme@${domain}";
            certs.${fqdn}.reloadServices = [ "postfix.service" ];
          };

          # Certificates over HTTP-01, and the MTA-STS policies.
          services.nginx = {
            enable = true;
            virtualHosts = {
              # On 443 it also shows dns-sync the key port 25 serves (DaneGuard).
              ${fqdn} = {
                enableACME = true;
                forceSSL = true;
                locations."/".return = "302 https://${home.services.roundcube.hostName}/";
              };
            }
            # Senders fetch the MTA-STS policy for each domain and then require valid TLS to the listed MX.
            # The `mta-sts.<domain>` A records must exist before deploying, or the certificate can't be issued.
            // lib.genAttrs (map (mailDomain: "mta-sts.${mailDomain}") cfg.domains) (_: {
              enableACME = true;
              forceSSL = true;
              locations."= /.well-known/mta-sts.txt".alias = pkgs.writeText "mta-sts.txt" mtaStsPolicy;
            });
          };

          # The DNS records of the MX and every mail domain, see docs/mailserver.md. DKIM and autodiscovery are the mailserver's.
          dns.zones = lib.mkMerge (
            [
              {
                ${domain} = {
                  ${subdomain} = {
                    A.values = [ ip ];
                    # HELO SPF record: SPF for the server's own name (HELO, bounces with an empty sender).
                    TXT.values = [ "v=spf1 a -all" ];
                  };
                  # SRS: forwarded mail is sent from this domain.
                  ${srs} = {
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
                  "_dmarc.${srs}".TXT.values = [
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
              };
            }) cfg.domains
          );
        };
      };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.vps.ip;
    };
  };
}
