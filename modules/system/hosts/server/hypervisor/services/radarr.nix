{ inputs, self, ... }:
let
  subdomain = "radarr";
  domain = "krsnik.at";
  port = 7878;
in
{
  flake = {
    nixosModules.service-radarr = { config, lib, ... }: {
      imports = [
        self.nixosModules.firewall-from
        inputs.sops-nix.nixosModules.default
        self.nixosModules.monitoring-exportarr
        self.nixosModules.media-group
        self.nixosModules.shared-volumes
        self.nixosModules.service-radarr-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/radarr.sops.yaml";
        secrets = {
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
        };
      };

      topology.self.services.radarr.name = "Radarr";

      # Only homebase's reverse proxy (firewall-from): everything else, the other apps included, goes through the domain.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

      # Imports hardlink qbittorrent's files, which radarr may read but not write: the default 1 only allows linking files the caller owns or can write.
      # This VM runs nothing else, so its boundary replaces that protection.
      boot.kernel.sysctl."fs.protected_hardlinks" = 0;

      # Literal user name: deriving it from services.radarr would recurse.
      users.users.radarr = {
        isSystemUser = true;
        uid = lib.mkForce self.inventory.ids.radarr.uid;
      };

      services.radarr = {
        enable = true;
        # The library's group: Jellyfin reads through it, and it is how radarr reads the downloads.
        group = "media";
        settings.server.port = port;
      };

      monitoring.exportarr = {
        app = "radarr";
        url = "http://127.0.0.1:${toString port}";
        configFile = "${config.services.radarr.dataDir}/config.xml";
      };

      # No world-readable files on the shared volume.
      systemd.services.radarr.serviceConfig.UMask = lib.mkForce "0027";

      # The whole media volume as one mount: hardlinks don't cross mounts.
      shared-volumes.mounts."/data" = {
        volume = "managed";
        services = [ "radarr" ];
      };
    };

    nixosModules.service-radarr-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:d1a08dc1-71a7-43a9-a730-1115ffdf9002";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          radarr = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:radarr";

            mounts.${config.services.radarr.dataDir} = {
              device = "/dev/disk/by-uuid/c09d64a8-62cd-4705-9e93-12c4dd62929e";
              services = [ "radarr" ];
            };
          };
        };
      };
    };

    nixosModules.radarr = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.radarr = {
        memorySize = 1024;
        modules = [ self.nixosModules.service-radarr ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.radarr.ip}:${toString port}";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };
  };
}
