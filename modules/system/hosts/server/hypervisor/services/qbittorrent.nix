{ self, ... }: {
  flake = {
    nixosModules.qbittorrent = self.lib.sandbox "qbittorrent" (
      { guest, ... }: {
        topology.name = "qBittorrent";

        vm = {
          vcpu = 2;
          memorySize = 1536;
          memoryPriority = "low";
        };
        vpnGateway = "vpn-gateway";

        # Reached only through the reverse proxy: the other apps use the domain too.
        # No torrenting port: the VPN provider forwards none.
        expose.qbittorrent.port = 8080;

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:30f7fe06-94dd-457c-8abd-014607c9c9f6";
        persist.volume = {
          uuid = "9e71ce10-2068-4b0e-9a84-ddfeafe6ebaa";
          mountPoint = guest.services.qbittorrent.profileDir;
          services = [ "qbittorrent" ];
        };

        secrets.entries."apiKey" = { };

        nixos =
          {
            config,
            lib,
            pkgs,
            sandbox,
            ...
          }:
          let
            inherit (sandbox.expose.qbittorrent) port;
            exporterPort = 8090;
          in
          {
            imports = [ self.nixosModules.media-group ];

            sops = {
              templates.qbittorrent-exporter = {
                content = ''
                  QBITTORRENT_API_KEY=${config.sops.placeholder."apiKey"}
                '';
                restartUnits = [ "qbittorrent-exporter.service" ];
              };
            };

            # Literal user name: deriving it from services.qbittorrent would recurse.
            users.users.qbittorrent.uid = self.inventory.ids.qbittorrent.uid;

            # Configured in its WebUI, not in serverConfig: that would overwrite qBittorrent.conf on every start.
            services.qbittorrent = {
              enable = true;
              # The downloads' group: radarr and sonarr read (and hardlink) them through it.
              group = "media";
              webuiPort = port;
            };

            # Downloads readable by the media group, not by everyone.
            systemd.services.qbittorrent.serviceConfig.UMask = "0027";

            systemd.services.qbittorrent-exporter = {
              description = "Prometheus exporter for qBittorrent";
              wantedBy = [ "multi-user.target" ];
              after = [
                "qbittorrent.service"
                "sops-install-secrets.service"
              ];
              wants = [
                "qbittorrent.service"
                "sops-install-secrets.service"
              ];
              environment = {
                QBITTORRENT_BASE_URL = "http://127.0.0.1:${toString port}";
                EXPORTER_PORT = toString exporterPort;
              };
              serviceConfig = {
                EnvironmentFile = config.sops.templates.qbittorrent-exporter.path;
                ExecStart = lib.getExe' pkgs.prometheus-qbittorrent-exporter "qbit-exp";
                # It panics when qBittorrent isn't up yet or refuses the sign-in.
                Restart = "always";
                RestartSec = 30;
                DynamicUser = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                PrivateTmp = true;
                NoNewPrivileges = true;
              };
            };

            monitoring = {
              scrape.qbittorrent.port = exporterPort;
              dashboards.qbittorrent = {
                id = 23784;
                revision = 1;
                hash = "sha256-56tzNitgYqFp1Gv3RFNh0k1ZTnEt1+oC4YmFEsuhaxc=";
              };
            };

            # Only the downloads, at the paths radarr and sonarr see them: the hardlinks are theirs to make, and this internet-facing VM gets nothing else of the media.
            # The NAS maps every request from it to `qbittorrent` (docs/services/media.md).
            shared-volumes.mounts."/data/Downloads" = {
              volume = "managed";
              subPath = "Downloads";
              services = [ "qbittorrent" ];
            };
          };
      }
    );
  };
}
