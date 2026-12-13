{ inputs, self, ... }:
let
  domain = "krsnik.at";
  # The GUI, private, through homebase's reverse proxy.
  guiSubdomain = "syncthing";
  guiPort = 8384;
  # The sync protocol, published (dynamic DNS) and forwarded by the home connection to the VM.
  syncName = "sync";
  syncPort = 22000;
in
{
  flake = {
    nixosModules.service-syncthing = { config, ... }: {
      imports = [
        self.nixosModules.firewall-from
        inputs.sops-nix.nixosModules.default
        self.nixosModules.syncthing-mesh
        self.nixosModules.service-syncthing-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/syncthing.sops.yaml";
        secrets =
          let
            inherit (config.services.syncthing) user;
          in
          {
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
            "cert".owner = user;
            "key".owner = user;
            "gui/password".owner = user;
          };
      };

      topology.self.services.syncthing.name = "Syncthing";

      # The GUI only for homebase's reverse proxy (HTTPS there): nobody else on the LAN reaches it in plain HTTP.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ guiPort ];

      syncthing-mesh = {
        enable = true;
        name = "syncthing";
      };

      monitoring = {
        scrape.syncthing.port = guiPort;
        dashboards.syncthing = {
          id = 24238;
          revision = 3;
          hash = "sha256-6QanLoGb2oCvV35VTdcuBtgrIDjPUebQRZ29vJnj2Mk=";
        };
      };

      services.syncthing = {
        openDefaultPorts = true;
        guiAddress = "0.0.0.0:${toString guiPort}";
        cert = config.sops.secrets."cert".path;
        key = config.sops.secrets."key".path;
        guiPasswordFile = config.sops.secrets."gui/password".path;
        settings = {
          gui = {
            user = "admin";
            # /metrics otherwise wants the API key. The GUI port is open only to homebase's proxy, which hides /metrics,
            # and to the monitoring server (monitoring.scrape).
            metricsWithoutAuth = true;
          };
          options.maxFolderConcurrency = -1;
          # The phone's photo backup (syncthing-server): what is deleted on the phone stays here.
          folders."Camera".ignoreDelete = true;
          folders."Fotos-Mama".ignoreDelete = true;
        };
      };
    };

    nixosModules.service-syncthing-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:7afe04bc-7904-424b-b382-74fd270e2d96";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          syncthing = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:syncthing";

            mounts.${config.services.syncthing.dataDir} = {
              device = "/dev/disk/by-uuid/904000b9-b564-4218-a942-9555b699049f";
              services = [
                "syncthing"
                "syncthing-init"
              ];
            };
          };
        };
      };
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${syncName}.${domain}" = self.inventory.syncthing.ip;
    };

    nixosModules.syncthing-server = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.dns-zones
        self.nixosModules.reverse-proxy-vhosts
        self.nixosModules.syncthing-mesh
      ];

      microvm-services.syncthing = {
        memorySize = 1024;
        vcpu = 2;
        modules = [ self.nixosModules.service-syncthing ];
      };

      reverse-proxy.virtualHosts."${guiSubdomain}.${domain}".locations = {
        "/" = {
          proxyPass = "http://${self.inventory.syncthing.ip}:${toString guiPort}";
          recommendedProxySettings = true;
          # The GUI long-polls /rest/events for ~60s; nginx's default 60s read timeout cuts it and flashes "Syncthing seems to be down".
          extraConfig = "proxy_read_timeout 1h;";
        };

        # Served without sign-in (metricsWithoutAuth): only for the monitoring server, which scrapes the VM directly.
        "= /metrics".return = "404";
      };

      # No vhost for it: blocky would then resolve it to homebase. It resolves to the VM instead (nixosModules.blocky).
      dns.zones.${domain}.${syncName}.A.values = [ { dynamic = true; } ];

      syncthing-mesh.devices = {
        syncthing = {
          id = self.inventory.syncthing.syncthingId;
          addresses = [
            "tcp://${syncName}.${domain}:${toString syncPort}"
            "quic://${syncName}.${domain}:${toString syncPort}"
            "dynamic"
          ];
          allFolders = true;
          keepVersions = true;
        };

        phone = {
          id = self.inventory.phone.syncthingId;
          # Its MagicDNS name: Android's local discovery broadcasts are unreliable.
          addresses =
            let
              tailnet = self.nixosConfigurations.homebase.config.services.headscale.settings.dns.base_domain;
            in
            [
              "tcp://pixel-6a.${tailnet}:22000"
              "quic://pixel-6a.${tailnet}:22000"
              "dynamic"
            ];
          folders = {
            "Sync" = { };
            "Camera" = { };
            "WhatsApp" = { };
          };
        };

        # Not on the tailnet: it dials the server (tcp://sync.krsnik.at), the server never dials it.
        phone-mother = {
          id = self.inventory.phone-mother.syncthingId;
          folders = {
            "Fotos-Mama" = { };
            "Sync-Mama" = { };
            "WhatsApp-Mama" = { };
          };
        };
      };

      # The phone's own folders, shared only with the server.
      syncthing-mesh.folders = {
        # DCIM, Send Only on the phone. A backup, not a mirror: the server ignores the phone's deletions (ignoreDelete in service-syncthing), so clearing the phone keeps the photos here.
        "Camera".id = "dd4ku-jja7z";
        # WhatsApp rotates its backups itself; replaced or deleted ones stay in the server's trash can for two weeks.
        "WhatsApp" = {
          id = "89y9t-k0aof";
          versioning = {
            type = "trashcan";
            params.cleanoutDays = "14";
          };
        };

        # The mother's phone, like the phone's folders above.
        # Pictures, Send Only on her phone; a backup like Camera (ignoreDelete in service-syncthing).
        "Fotos-Mama".id = "hicyu-qrze1";
        # The same policy as the Sync folder (workstation/syncthing.nix): staggered, for a year.
        "Sync-Mama" = {
          id = "rrmq5-va4px";
          versioning = {
            type = "staggered";
            params.maxAge = toString (365 * 24 * 60 * 60); # 1 year
          };
        };
        "WhatsApp-Mama" = {
          id = "18b88-j1hsz";
          versioning = {
            type = "trashcan";
            params.cleanoutDays = "14";
          };
        };
      };
    };
  };
}
