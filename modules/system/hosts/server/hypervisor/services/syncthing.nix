{ self, ... }: {
  flake = {
    # The sync protocol's name resolves to the VM on the LAN, not to homebase.
    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping.${(self.lib.configOf "syncthing").sandbox.forwarded.sync.fqdn} =
        self.inventory.syncthing.ip;
    };

    nixosModules.syncthing-server = self.lib.sandbox "syncthing" (
      { guest, ... }: {
        topology.name = "Syncthing";

        vm = {
          memorySize = 1024;
          vcpu = 2;
        };

        # The GUI, private: only homebase's reverse proxy (HTTPS there) reaches it, nobody else on the LAN in plain HTTP.
        expose.syncthing = {
          port = 8384;
          # The GUI long-polls /rest/events for ~60s; nginx's default 60s read timeout cuts it and flashes "Syncthing seems to be down".
          vhost.locations."/".extraConfig = "proxy_read_timeout 1h;";
        };

        # The sync protocol, published (dynamic DNS) and forwarded by the home connection to the VM.
        # No vhost for it: blocky would then resolve it to homebase. It resolves to the VM instead (nixosModules.blocky).
        forwarded.sync = {
          name = "sync";
          port = 22000;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:7afe04bc-7904-424b-b382-74fd270e2d96";
        persist.volume = {
          uuid = "904000b9-b564-4218-a942-9555b699049f";
          mountPoint = guest.services.syncthing.dataDir;
          services = [
            "syncthing"
            "syncthing-init"
          ];
        };

        secrets.entries =
          let
            inherit (guest.services.syncthing) user;
          in
          {
            "cert".owner = user;
            "key".owner = user;
            "gui/password".owner = user;
          };

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          let
            gui = sandbox.expose.syncthing;
          in
          {
            imports = [ self.nixosModules.syncthing-mesh ];

            syncthing-mesh = {
              enable = true;
              name = "syncthing";
            };

            monitoring = {
              # On the GUI port: the vhost hides it while the monitoring server runs (sandboxes).
              scrape = lib.mkIf config.monitoring.serverEnabled { syncthing.port = gui.port; };
              dashboards.syncthing = {
                id = 24238;
                revision = 3;
                hash = "sha256-6QanLoGb2oCvV35VTdcuBtgrIDjPUebQRZ29vJnj2Mk=";
              };
            };

            services.syncthing = {
              openDefaultPorts = true;
              guiAddress = "0.0.0.0:${toString gui.port}";
              cert = config.sops.secrets."cert".path;
              key = config.sops.secrets."key".path;
              guiPasswordFile = config.sops.secrets."gui/password".path;
              settings = {
                gui = {
                  user = "admin";
                  # /metrics otherwise wants the API key. The GUI port is open only to homebase's proxy, which hides /metrics,
                  # and to the monitoring server (monitoring.scrape). Only while there is one.
                  metricsWithoutAuth = config.monitoring.serverEnabled;
                };
                options.maxFolderConcurrency = -1;
                # The phone's photo backup (syncthing-server): what is deleted on the phone stays here.
                folders."Camera".ignoreDelete = true;
                folders."Fotos-Mama".ignoreDelete = true;
              };
            };
          };

        # The server as a device of the mesh, in every machine's config: the sandbox only says how it's reached.
        host =
          { sandbox, ... }:
          let
            inherit (sandbox.forwarded) sync;
          in
          {
            imports = [ self.nixosModules.syncthing-mesh ];

            syncthing-mesh.devices = {
              syncthing = {
                id = self.inventory.syncthing.syncthingId;
                addresses = [
                  "tcp://${sync.fqdn}:${toString sync.port}"
                  "quic://${sync.fqdn}:${toString sync.port}"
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
              # DCIM, Send Only on the phone. A backup, not a mirror: the server ignores the phone's deletions (ignoreDelete in the sandbox above), so clearing the phone keeps the photos here.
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
              # Pictures, Send Only on her phone; a backup like Camera (ignoreDelete in the sandbox above).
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
      }
    );
  };
}
