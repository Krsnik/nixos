{ self, ... }: {
  flake = {
    nixosModules.vps = { config, lib, ... }: {
      imports = [
        self.nixosModules.tailnet-client
        # Mails when home's monitoring goes silent: the one machine away from home, with its own mailserver.
        self.nixosModules.monitoring-dead-mans-switch
        self.nixosModules.impermanent-root
      ];

      # tailscaled's node key: a new one joins as a new node, and its address (inventory tailnetIp) is pinned.
      impermanent-root.directories = [
        {
          directory = "/var/lib/tailscale";
          mode = "0700";
        }
      ];

      # In the tailnet with a key of its own, tagged tag:vps:
      # the headscale policy (vpn-server.nix) lets it answer but not open connections,
      # so a break-in here doesn't reach the LAN behind homebase.
      sops.secrets."tailnet/authKey".sopsFile = self.lib.rootPath "secrets/hosts/vps.sops.yaml";
      services.tailscale = {
        authKeyFile = config.sops.secrets."tailnet/authKey".path;
        # Direct connections instead of relaying through a DERP server.
        openFirewall = true;
        # Keep the local unbound as resolver:
        # tailscale's DNS forwards to homebase's blocky, which the vps may not reach (policy),
        # and the mailserver needs its own DNSSEC-validating resolver for DANE.
        # With the tailnet down, DNS on the vps would stop, and with it mail.
        extraSetFlags = [ "--accept-dns=false" ];
      };

      # Monitored over the tailnet: the monitoring VM scrapes it at its tailnet address (the agent opens the exporter ports to that VM alone),
      # and it pushes its journal to the VM's.
      monitoring = {
        address = self.inventory.vps.tailnetIp;
        serverAddress = self.inventory.monitoring.tailnetIp;
        internetProbe.enable = true;
      };

      # The vps has under 1 GiB of RAM, and the mailserver comes first: the monitoring units get a memory cap,
      # and the kernel's OOM killer picks them before postfix, dovecot or rspamd.
      systemd.services =
        let
          secondary = {
            MemoryMax = "150M";
            OOMScoreAdjust = 500;
          };
        in
        # The agent and the exporters it adds for nginx, PostgreSQL (Roundcube), Redis (rspamd) and postfix, the backup dump and the dead man's switch: none of them serves mail.
        lib.genAttrs
          [
            "alloy"
            "prometheus-node-exporter"
            "prometheus-nginx-exporter"
            "prometheus-postgres-exporter"
            "prometheus-redis-exporter"
            "prometheus-postfix-exporter"
            # The nightly dump for the backups.
            "postgresqlBackup-roundcube"
            # The check of home's monitoring.
            "dead-mans-switch"
          ]
          (_: {
            serviceConfig = secondary;
          });

      networking.firewall.allowPing = false;

      topology.self = {
        interfaces.enX0.addresses = [ self.inventory.vps.ip ];
      };

      # IPv6 is off on purpose: Gandi hands out addresses from a /64 shared with other customers,
      # and Spamhaus lists IPv6 per /64, so a neighbour's spam lands our mail in spam folders.
      services.postfix.settings.main.inet_protocols = "ipv4";

      # Outside state: the mailserver generates its DKIM keys (/var/dkim/<domain>.mail.txt);
      # a new key needs its new public half here.
      dns.zones = {
        "krezzlu.com"."mail._domainkey".TXT.values = [
          "v=DKIM1; k=rsa; s=email; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAod4as4VH6RObdNCEEap+c1FEVsbzFAfvfnzOAI/x1ntxzoE1f49CZkKO8DAXm07GjFFLzcSaTevxZK95P7Of+yHfLH1TJNIyiK7L4sJNMZ+RMwun4EUAYXAuTfsg+UROtjNYbw7X9jwHJekowKiLrLP7HJPHhZytI7OlJ2g0hHg+6N5NEzECjzzDdjZ3a0SL1ZUnpLGZe7CU5h2s/srnjkl7ZDYwSSkP3SJhcCkN9pzRsM7kZ/7TEEVN0F7Tf5JfYmm5Kd/vrjiVVSEEooV2/b+/N+vNmdRkx3wZ2exZnzxEkR5YJYSm8hjDhAKnCxxR1etDv6Qb+zAW2MaBEtSAlwIDAQAB"
        ];
        "krsnik.at"."mail._domainkey".TXT.values = [
          "v=DKIM1; k=rsa; s=email; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEArrQYrVgD+pRIKVRDaBZRn+oBu259LeMcWByJRl2FFzmpik81FExMNoOyRnIUjDwBz82kubgBjS7m7qwyhVd1+aLLv+YpCsGqyOZiJznxU7nEU3S0IHNyUz6SulNCs6Rta2mV+GGJOIpcBS5Fstj/I5X7kMbawOCp9OaH2zaIoN1Lj+83nplo+jJvwIlpGicvN/E54WDGqdX0r+p0IcPTYjpAl7uB2puKCmvuxsD7HSnpVXrfycm9BTFbAyQRlsr9n6SBBP7lS33gc5inxRzduOUBAG48j+Xu6pcGfF0V1nttWp12d7A+K5mdw58ayzpyD0YX7QgCah3n8pfzEDlUywIDAQAB"
        ];
        "krsnik.at"."mail._domainkey.srs.mail".TXT.values = [
          "v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA0ErUq92ngkzvR6/IbhYQY1hPic3jpWeRm8mP4gj4nEERZ0MEa7JV5M1jJneImqFaCWsCM2b3Cn2ghT+mAYyZcwkb8s6Ig/qIWw3ZyQfMYp37QawWJhH1pOgq0Ir4ppjrarlmO7nvUcy3GI32khDWXJHWtuwJOmJCWeQT8bphCdwTEFn+p9L/y/wJiseO4G56wOP2Xq8pkW538nZSi2Tud/B8CaGQy889YaOWIcd9vcAPH3rMSgXIoIBqCyVg/0Z82EbGp9x61LYCQnXRiZlYa4u1FQYJSX7VoqoOpe7PK77iq2CFn6oirGNEE5WLeeTXRTCuLZC03M34mDEuS2sHzQIDAQAB"
        ];
      };

      # This host's TLS key, pinned by DANE. Changing it is a key rollover, see docs/mailserver.md.
      mailserver-dane = {
        tlsKey = 1;
        csrDir = "modules/system/hosts/server/vps/tls";
      };

      boot.loader.grub.configurationLimit = 10;
      services.journald.settings.Journal.SystemMaxUse = "200M";
      # rspamd and a deploy's nix-daemon can peak together; without swap that ends in the OOM killer.
      server-disko = {
        device = "/dev/xvda";
        boot = "bios";
        swapSize = "1G";
      };

      time.timeZone = "Europe/Vienna";

      i18n.defaultLocale = "en_US.UTF-8";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "de_AT.UTF-8";
        LC_IDENTIFICATION = "de_AT.UTF-8";
        LC_MEASUREMENT = "de_AT.UTF-8";
        LC_MONETARY = "de_AT.UTF-8";
        LC_NAME = "de_AT.UTF-8";
        LC_NUMERIC = "de_AT.UTF-8";
        LC_PAPER = "de_AT.UTF-8";
        LC_TELEPHONE = "de_AT.UTF-8";
        LC_TIME = "de_AT.UTF-8";
      };
    };
  };
}
