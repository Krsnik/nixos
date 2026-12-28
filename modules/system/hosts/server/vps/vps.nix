{ self, ... }: {
  flake = {
    nixosModules.vps = { config, lib, ... }: {
      imports = [
        self.nixosModules.tailnet-client
        # Reports when home's monitoring goes silent: the one machine away from home.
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
      # the headscale policy (vpn-server.nix) lets it answer and open connections only to the mailserver's port 25 and the monitoring,
      # so a break-in here doesn't reach the LAN behind homebase.
      sops.secrets."tailnet/authKey".sopsFile = self.lib.rootPath "secrets/hosts/vps.sops.yaml";
      services.tailscale = {
        authKeyFile = config.sops.secrets."tailnet/authKey".path;
        # Direct connections instead of relaying through a DERP server.
        openFirewall = true;
        # Keep the local unbound as resolver:
        # tailscale's DNS forwards to homebase's blocky, which the vps may not reach (policy),
        # and the relay needs its own DNSSEC-validating resolver for DANE.
        # With the tailnet down, DNS on the vps would stop, and with it mail.
        extraSetFlags = [ "--accept-dns=false" ];
      };

      # Monitored over the tailnet: the monitoring VM scrapes it at its tailnet address (the agent opens the exporter ports to that VM alone),
      # and it pushes its journal to the VM's.
      monitoring = {
        address = self.inventory.vps.tailnetIp;
        serverAddress = self.inventory.monitoring.tailnetIp;
        internetProbe.enable = true;
        deadMansSwitch.ntfyDomain = "offsite.ntfy.krsnik.at";
      };
      dns.zones."krsnik.at"."offsite.ntfy".A.values = [ self.inventory.vps.ip ];

      # The vps has under 1 GiB of RAM, and the mail relay comes first: everything else gets a memory cap,
      # and the kernel's OOM killer picks it before postfix.
      systemd.services =
        let
          secondary = {
            MemoryMax = "150M";
            OOMScoreAdjust = 500;
          };
        in
        # The agent and the exporters it adds for nginx and postfix, and the dead man's switch: none of them relays mail.
        lib.genAttrs
          [
            "prometheus-node-exporter"
            "prometheus-nginx-exporter"
            "prometheus-postfix-exporter"
            # The check of home's monitoring, and its push notifications.
            "dead-mans-switch"
            "ntfy-sh"
          ]
          (_: {
            serviceConfig = secondary;
          })
        // {
          # With 150M its own program doesn't stay in memory: it is read from disk over and over, and the probes arrive too late.
          alloy.serviceConfig = secondary // {
            MemoryMax = "300M";
          };
        };

      networking.firewall.allowPing = false;

      topology.self = {
        interfaces.enX0.addresses = [ self.inventory.vps.ip ];
      };

      # IPv6 is off on purpose: Gandi hands out addresses from a /64 shared with other customers,
      # and Spamhaus lists IPv6 per /64, so a neighbour's spam lands our mail in spam folders.
      services.postfix.settings.main.inet_protocols = "ipv4";

      # This host's TLS key, pinned by DANE. Changing it is a key rollover, see docs/mailserver.md.
      mailserver-dane = {
        tlsKey = 1;
        csrDir = "modules/system/hosts/server/vps/tls";
      };

      boot.loader.grub.configurationLimit = 10;
      services.journald.settings.Journal.SystemMaxUse = "200M";
      # A deploy's nix-daemon can need more than the RAM; without swap that ends in the OOM killer.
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
