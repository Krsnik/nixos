{ self, ... }: {
  flake = {
    # The mailserver with everything personal around it: mailboxes, calendars, address books, webmail (docs/mailserver.md).
    # The vps only relays (nixosModules.mail-relay).
    nixosModules.mail = self.lib.sandbox "mail" (
      { guest, lib, ... }:
      let
        fqdn = guest.mailserver.fqdn;
      in
      {
        topology.service = "mailserver";

        vm = {
          vcpu = 2;
          memorySize = 1792;
          cpuWeight = 400;
        };

        expose = {
          webmail = {
            port = 80;
            public = true;
            topologyService = "roundcube";
            # Attachments, as large as Roundcube takes them.
            vhost.extraConfig = "client_max_body_size ${guest.services.roundcube.maxAttachmentSize};";
          };
          cal = {
            port = 5232;
            public = true;
            topologyService = "radicale";
            vhost.locations."/".extraConfig = ''
              proxy_set_header  X-Script-Name "";
              proxy_pass_header Authorization;
            '';
          };
        };

        # Mail clients away from home and outside the tailnet.
        forwarded = {
          imaps = {
            name = "mail";
            inherit (guest.mailserver.listeners.imaps) port;
          };
          submissions = {
            name = "mail";
            inherit (guest.mailserver.listeners.submissions) port;
          };
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:13241695-42b3-4e4a-8856-49a34ebe564e";
        persist.volume = {
          uuid = "6b3fb7a3-dc11-481c-a233-c0171d200225";
          mountPoint = "/mnt/services/mail";
          postgresql = true;
          # The root is wiped on every restart: whatever isn't here is gone, so a service must never start without its directory.
          directories = {
            vmail = {
              user = guest.mailserver.storage.owner;
              group = guest.mailserver.storage.group;
              mode = "2770";
              bindTo = guest.mailserver.storage.path;
              services = [ "dovecot" ];
            };
            dovecot = {
              user = "root";
              mode = "0755";
              bindTo = "/var/lib/dovecot";
              services = [ "dovecot" ];
            };
            dkim = {
              user = "rspamd";
              mode = "0755";
              bindTo = guest.mailserver.dkim.keyDirectory;
              services = [ "rspamd" ];
            };
            # The queue: mail the relay has handed over, and mail on its way out.
            postfix = {
              user = "root";
              mode = "0755";
              bindTo = "/var/lib/postfix";
              services = [
                "postfix-setup"
                "postfix"
              ];
            };
            # The SRS secret: bounces to forwarded mail are verified against it.
            postsrsd = {
              user = "postsrsd";
              mode = "0750";
              bindTo = "/var/lib/postsrsd";
              services = [
                "postsrsd-generate-secrets"
                "postsrsd"
              ];
            };
            # What the spam filter learned.
            rspamd = {
              user = "rspamd";
              bindTo = "/var/lib/rspamd";
              services = [ "rspamd" ];
            };
            redis-rspamd = {
              user = "redis-rspamd";
              bindTo = "/var/lib/redis-rspamd";
              services = [ "redis-rspamd" ];
            };
            # The certificate: Let's Encrypt limits how often it is issued.
            acme = {
              user = "acme";
              mode = "0755";
              bindTo = "/var/lib/acme";
              services = [
                "acme-setup"
                "acme-${fqdn}"
                "acme-order-renew-${fqdn}"
              ];
            };
            radicale = {
              user = "radicale";
              mode = "0750";
              bindTo = "/var/lib/radicale";
              services = [ "radicale" ];
            };
            # Its DES key: without it, stored passwords are lost.
            roundcube = {
              user = "roundcube";
              bindTo = "/var/lib/roundcube";
              services = [
                "roundcube-setup"
                "phpfpm-roundcube"
              ];
            };
            roundcube-dump = {
              user = "postgres";
              bindTo = guest.services.postgresqlBackup.location;
              services = [ "postgresqlBackup-roundcube" ];
            };
            # Its node key: a new one joins with a new address, and the relay delivers to this one (inventory tailnetIp).
            tailscaled = {
              user = "root";
              bindTo = "/var/lib/tailscale";
              services = [ "tailscaled" ];
            };
          };
        };

        secrets.entries = {
          "tailnet/authKey" = { };
          "radicale/gabriele@krsnik.at/hashedPassword" = { };
        }
        // lib.mapAttrs' (
          address: _: lib.nameValuePair "mailserver/${address}/hashedPassword" { }
        ) guest.mailserver.accounts;

        nixos =
          {
            config,
            sandbox,
            ...
          }:
          {
            imports = [
              self.nixosModules.mailserver
              self.nixosModules.radicale
              self.nixosModules.webmail
              self.nixosModules.tailnet-client
            ];

            # In the tailnet only for the relay (tag:mail, see the headscale policy in vpn-server.nix).
            services.tailscale = {
              authKeyFile = config.sops.secrets."tailnet/authKey".path;
              # The local unbound stays the resolver, as the spam filter needs one of its own.
              extraSetFlags = [ "--accept-dns=false" ];
            };

            # unbound doesn't know the LAN's names (blocky), and Roundcube uses both.
            networking.hosts = {
              "127.0.0.1" = [ config.mailserver.fqdn ];
              ${self.inventory.homebase.ip} = [ sandbox.expose.cal.fqdn ];
            };
          };

        host =
          { lib, ... }:
          let
            mail = self.lib.configOf "mail";
          in
          {
            # Only the certificate's challenge goes through homebase, clients connect to the VM (nixosModules.blocky).
            reverse-proxy.virtualHosts.${mail.mailserver.fqdn} = {
              public = true;
              lanRecord = false;
              topologyService = "mailserver";
              locations."/.well-known/acme-challenge/" = {
                proxyPass = "http://${self.inventory.mail.ip}:80";
                recommendedProxySettings = true;
              };
              locations."/".return = "302 https://${mail.services.roundcube.hostName}/";
            };

            dns.zones = lib.mkMerge (
              [
                # Outside state: the mailserver generates its DKIM keys (/var/dkim/<domain>.mail.txt); a new key needs its new public half here.
                {
                  "krezzlu.com"."mail._domainkey".TXT.values = [
                    "v=DKIM1; k=rsa; s=email; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAod4as4VH6RObdNCEEap+c1FEVsbzFAfvfnzOAI/x1ntxzoE1f49CZkKO8DAXm07GjFFLzcSaTevxZK95P7Of+yHfLH1TJNIyiK7L4sJNMZ+RMwun4EUAYXAuTfsg+UROtjNYbw7X9jwHJekowKiLrLP7HJPHhZytI7OlJ2g0hHg+6N5NEzECjzzDdjZ3a0SL1ZUnpLGZe7CU5h2s/srnjkl7ZDYwSSkP3SJhcCkN9pzRsM7kZ/7TEEVN0F7Tf5JfYmm5Kd/vrjiVVSEEooV2/b+/N+vNmdRkx3wZ2exZnzxEkR5YJYSm8hjDhAKnCxxR1etDv6Qb+zAW2MaBEtSAlwIDAQAB"
                  ];
                  "krsnik.at"."mail._domainkey".TXT.values = [
                    "v=DKIM1; k=rsa; s=email; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEArrQYrVgD+pRIKVRDaBZRn+oBu259LeMcWByJRl2FFzmpik81FExMNoOyRnIUjDwBz82kubgBjS7m7qwyhVd1+aLLv+YpCsGqyOZiJznxU7nEU3S0IHNyUz6SulNCs6Rta2mV+GGJOIpcBS5Fstj/I5X7kMbawOCp9OaH2zaIoN1Lj+83nplo+jJvwIlpGicvN/E54WDGqdX0r+p0IcPTYjpAl7uB2puKCmvuxsD7HSnpVXrfycm9BTFbAyQRlsr9n6SBBP7lS33gc5inxRzduOUBAG48j+Xu6pcGfF0V1nttWp12d7A+K5mdw58ayzpyD0YX7QgCah3n8pfzEDlUywIDAQAB"
                  ];
                  "krsnik.at"."mail._domainkey.srs.mail".TXT.values = [
                    "v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA0ErUq92ngkzvR6/IbhYQY1hPic3jpWeRm8mP4gj4nEERZ0MEa7JV5M1jJneImqFaCWsCM2b3Cn2ghT+mAYyZcwkb8s6Ig/qIWw3ZyQfMYp37QawWJhH1pOgq0Ir4ppjrarlmO7nvUcy3GI32khDWXJHWtuwJOmJCWeQT8bphCdwTEFn+p9L/y/wJiseO4G56wOP2Xq8pkW538nZSi2Tud/B8CaGQy889YaOWIcd9vcAPH3rMSgXIoIBqCyVg/0Z82EbGp9x61LYCQnXRiZlYa4u1FQYJSX7VoqoOpe7PK77iq2CFn6oirGNEE5WLeeTXRTCuLZC03M34mDEuS2sHzQIDAQAB"
                  ];
                }
              ]
              # Autodiscovery (RFC 6186) for the enabled listeners: 465 and 993; STARTTLS (587, 143) is off, per RFC 8314.
              ++ map (domain: {
                ${domain} = lib.concatMapAttrs (
                  service: listener:
                  lib.optionalAttrs listener.enable {
                    "_${service}._tcp".SRV.values = [
                      {
                        priority = 5;
                        weight = 0;
                        inherit (listener) port;
                        target = "${mail.mailserver.fqdn}.";
                      }
                    ];
                  }
                ) (lib.getAttrs [ "imaps" "imap" "submissions" "submission" ] mail.mailserver.listeners);
              }) mail.mailserver.domains
            );
          };
      }
    );
  };
}
