{ inputs, self, ... }:
let
  subdomain = "cleanuparr";
  domain = "krsnik.at";
  port = 11011;
  # Its state: the settings, the SQLite database and the logs (CLEANUPARR_CONFIG_PATH; no NixOS module to take it from).
  dataDir = "/var/lib/cleanuparr";
in
{
  flake = {
    nixosModules.service-cleanuparr =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          self.nixosModules.firewall-from
          self.nixosModules.media-group
          self.nixosModules.shared-volumes
          self.nixosModules.service-cleanuparr-filesystem
        ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/services/cleanuparr.sops.yaml";
          secrets = {
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          };
        };

        topology.self.services.cleanuparr.name = "Cleanuparr";

        # Only homebase's reverse proxy (firewall-from): it reaches the other apps through their domains too.
        networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

        users.users.cleanuparr = {
          isSystemUser = true;
          uid = self.inventory.ids.cleanuparr.uid;
          # Reads the downloads through the media group.
          group = "media";
          home = dataDir;
        };

        systemd.services.cleanuparr = {
          description = "Cleanuparr";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];

          environment = {
            # Otherwise it writes next to its binary, in the Nix store.
            CLEANUPARR_CONFIG_PATH = dataDir;
            PORT = toString port;
            DOTNET_CLI_TELEMETRY_OPTOUT = "1";
          };

          serviceConfig = {
            Type = "simple";
            User = "cleanuparr";
            Group = "media";
            ExecStart = lib.getExe pkgs.cleanuparr;
            Restart = "on-failure";
            UMask = "0027";

            # Hardening as in nixpkgs' servarr modules.
            CapabilityBoundingSet = "";
            NoNewPrivileges = true;
            ProtectHome = true;
            ProtectSystem = "strict";
            ReadWritePaths = [ dataDir ];
            ProtectClock = true;
            ProtectKernelLogs = true;
            PrivateTmp = true;
            PrivateDevices = true;
            PrivateUsers = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
            RestrictSUIDSGID = true;
            RemoveIPC = true;
            ProtectHostname = true;
            ProtectProc = "invisible";
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
              "AF_UNIX"
            ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            LockPersonality = true;
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
          };
        };

        # Its download cleaner checks the downloads' link counts to find torrents that were never imported, at the paths qBittorrent reports.
        # A file's link count is visible from its own path, so only the downloads, where qBittorrent sees them.
        # Read-only: it deletes through qBittorrent's API.
        shared-volumes.mounts."/data/Downloads" = {
          volume = "managed";
          subPath = "Downloads";
          readOnly = true;
          services = [ "cleanuparr" ];
        };
      };

    nixosModules.service-cleanuparr-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:3acb3a60-b47a-4c7f-a262-a3a5245ebffa";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          cleanuparr = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:cleanuparr";

            mounts.${dataDir} = {
              device = "/dev/disk/by-uuid/38882b8b-675c-4fb1-938d-dc4949e5a4c9";
              services = [ "cleanuparr" ];
            };
          };
        };
      };

      # The mount point's owner once mounted (nvme-of applies the tmpfiles rules under its mounts).
      systemd.tmpfiles.settings.cleanuparr.${dataDir}.d = {
        user = "cleanuparr";
        group = "media";
        mode = "0750";
      };
    };

    nixosModules.cleanuparr = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
        self.nixosModules.unfree
      ];

      # Its Transmission client library (Cleanuparr's fork) is marked unfree in nixpkgs.
      # Allowed here: the microvms are built from the hypervisor's nixpkgs instance.
      allowedUnfreePackageNames = [ "transmission-api-rpc" ];

      microvm-services.cleanuparr = {
        memorySize = 1024;
        modules = [ self.nixosModules.service-cleanuparr ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.cleanuparr.ip}:${toString port}";
        recommendedProxySettings = true;
        # Its UI updates live (SignalR).
        proxyWebsockets = true;
      };
    };
  };
}
