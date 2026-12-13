{ inputs, self, ... }:
let
  subdomain = "sonarr";
  domain = "krsnik.at";
  port = 8989;
in
{
  flake = {
    nixosModules.service-sonarr = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.monitoring-exportarr
        self.nixosModules.firewall-from
        self.nixosModules.media-group
        self.nixosModules.shared-volumes
        self.nixosModules.service-sonarr-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/sonarr.sops.yaml";
        secrets = {
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
        };
      };

      topology.self.services.sonarr.name = "Sonarr";

      # Only homebase's reverse proxy (firewall-from): everything else, the other apps included, goes through the domain.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

      # Imports hardlink qbittorrent's files, which sonarr may read but not write: the default 1 only allows linking
      # files the caller owns or can write. This VM runs nothing else, so its boundary replaces that protection.
      boot.kernel.sysctl."fs.protected_hardlinks" = 0;

      # Literal user name: deriving it from services.sonarr would recurse.
      users.users.sonarr = {
        isSystemUser = true;
        uid = lib.mkForce self.inventory.ids.sonarr.uid;
      };

      services.sonarr = {
        enable = true;
        # The library's group: Jellyfin reads through it, and it is how sonarr reads the downloads.
        group = "media";
        settings.server.port = port;
      };

      monitoring.exportarr = {
        app = "sonarr";
        url = "http://127.0.0.1:${toString port}";
        configFile = "${config.services.sonarr.dataDir}/config.xml";
      };

      # No world-readable files on the shared volume.
      systemd.services.sonarr.serviceConfig.UMask = lib.mkForce "0027";

      # The whole media volume as one mount: hardlinks don't cross mounts.
      shared-volumes.mounts."/data" = {
        volume = "managed";
        services = [ "sonarr" ];
      };
    };

    nixosModules.service-sonarr-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:1f8fddeb-6715-489c-9bfd-64007e414b1e";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          sonarr = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:sonarr";

            mounts.${config.services.sonarr.dataDir} = {
              device = "/dev/disk/by-uuid/d4ce06a4-a487-4df4-a8d6-5ec8b4fa2d78";
              services = [ "sonarr" ];
            };
          };
        };
      };
    };

    nixosModules.sonarr = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.sonarr = {
        memorySize = 2560;
        modules = [ self.nixosModules.service-sonarr ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.sonarr.ip}:${toString port}";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };
  };
}
