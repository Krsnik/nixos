{ self, ... }: {
  flake = {
    nixosModules.cleanuparr = self.lib.sandbox "cleanuparr" {
      topology.name = "Cleanuparr";

      vm = {
        memorySize = 1024;
        memoryPriority = "low";
      };

      # Reached only through the reverse proxy: it reaches the other apps through their domains too.
      expose.cleanuparr = {
        port = 11011;
        # Its UI updates live (SignalR).
        websockets = true;
      };

      # Its state: the settings, the SQLite database and the logs (CLEANUPARR_CONFIG_PATH; no NixOS module to take it from).
      persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:3acb3a60-b47a-4c7f-a262-a3a5245ebffa";
      persist.volume = {
        uuid = "38882b8b-675c-4fb1-938d-dc4949e5a4c9";
        mountPoint = "/var/lib/cleanuparr";
        services = [ "cleanuparr" ];
        # The mount point's owner once mounted.
        directories."." = {
          user = "cleanuparr";
          group = "media";
          mode = "0750";
        };
      };

      nixos =
        {
          config,
          lib,
          pkgs,
          sandbox,
          ...
        }:
        let
          dataDir = sandbox.persist.volume.mountPoint;
        in
        {
          imports = [ self.nixosModules.media-group ];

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
              PORT = toString sandbox.expose.cleanuparr.port;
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

      # Its Transmission client library (Cleanuparr's fork) is marked unfree in nixpkgs.
      # Allowed on the host: the microvms are built from the hypervisor's nixpkgs instance.
      host = {
        imports = [ self.nixosModules.unfree ];
        allowedUnfreePackageNames = [ "transmission-api-rpc" ];
      };
    };
  };
}
