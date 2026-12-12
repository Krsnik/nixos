{ inputs, self, ... }:
let
  subdomain = "track";
  domain = "krsnik.at";
  port = 3000;
  # The module's fixed state directory (secrets, watched imports, storage); PostgreSQL lives below it on the same volume.
  dataDir = "/var/lib/dawarich";
in
{
  flake = {
    # Dawarich with its PostGIS database and Redis in the VM (the module's createLocally).
    nixosModules.service-dawarich = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.firewall-from
        self.nixosModules.service-dawarich-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/dawarich.sops.yaml";
        secrets = {
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
        };
      };

      topology.self.services.dawarich.name = "Dawarich";

      # Only homebase's reverse proxy (firewall-from).
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

      services.dawarich = {
        enable = true;
        localDomain = "${subdomain}.${domain}";
        # homebase proxies to puma directly; it serves public/ itself (public_file_server).
        configureNginx = false;
        webPort = port;
      };

      services.postgresql.dataDir = "/var/lib/postgresql";

      systemd.tmpfiles.rules = [
        "d ${config.services.postgresql.dataDir} 0700 ${config.users.users.postgres.name} ${config.users.groups.postgres.name} - -"
      ];
    };

    nixosModules.service-dawarich-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:b0b8994a-7832-483d-8d0c-3047d0d44ca1";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          dawarich = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:dawarich";

            mounts = {
              ${dataDir} = {
                device = "/dev/disk/by-uuid/2ce35315-862d-4eb4-96be-52931affd526";
                services = [
                  "dawarich-init-credentials"
                  "dawarich-init-db"
                  "dawarich-web"
                ]
                ++ map (name: "dawarich-sidekiq-${name}") (
                  builtins.attrNames config.services.dawarich.sidekiqProcesses
                );
              };
              ${config.services.postgresql.dataDir} = {
                device = "${dataDir}/postgresql";
                extraOptions = [ "bind" ];
                services = [ "postgresql" ];
              };
            };
          };
        };
      };

      # The mount point's owner once mounted (nvme-of applies the tmpfiles rules under its mounts).
      # The bind mount's source too, so an empty volume works.
      systemd.tmpfiles.settings.dawarich = {
        ${dataDir}.d = {
          user = "dawarich";
          group = "dawarich";
          mode = "0750";
        };
        "${dataDir}/imports".d = {
          user = "dawarich";
          group = "dawarich";
          mode = "0750";
        };
        "${dataDir}/postgresql".d = {
          user = "postgres";
          group = "postgres";
          mode = "0700";
        };
      };
    };

    nixosModules.dawarich = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.dawarich = {
        vcpu = 2;
        memorySize = 2560;
        modules = [ self.nixosModules.service-dawarich ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        public = true;
        topologyService = "dawarich";

        locations."/" = {
          proxyPass = "http://${self.inventory.dawarich.ip}:${toString port}";
          recommendedProxySettings = true;
          # Live map updates (Action Cable).
          proxyWebsockets = true;
        };

        # Imports (e.g. Google Takeout) are uploaded through the web UI.
        extraConfig = ''
          client_max_body_size 0;
        '';
      };
    };
  };
}
