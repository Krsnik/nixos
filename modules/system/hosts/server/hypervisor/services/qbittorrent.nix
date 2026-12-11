{ inputs, self, ... }:
let
  subdomain = "qbittorrent";
  domain = "krsnik.at";
  port = 8080;
in
{
  flake = {
    nixosModules.service-qbittorrent = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.firewall-from
        self.nixosModules.media-group
        self.nixosModules.shared-volumes
        self.nixosModules.vpn-gateway-client
        self.nixosModules.service-qbittorrent-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/qbittorrent.sops.yaml";
        secrets = {
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
        };
      };

      topology.self.services.qbittorrent.name = "qBittorrent";

      # Only homebase's reverse proxy (firewall-from): everything else, the other apps included, goes through the domain.
      # No torrenting port: the VPN provider forwards none.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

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

      # Only the downloads, at the paths radarr and sonarr see them: the hardlinks are theirs to make, and this internet-facing VM gets nothing else of the media.
      # The NAS maps every request from it to `qbittorrent` (docs/services/media.md).
      shared-volumes.mounts."/data/Downloads" = {
        volume = "managed";
        subPath = "Downloads";
        services = [ "qbittorrent" ];
      };
    };

    nixosModules.service-qbittorrent-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:30f7fe06-94dd-457c-8abd-014607c9c9f6";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          qbittorrent = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:qbittorrent";

            mounts.${config.services.qbittorrent.profileDir} = {
              device = "/dev/disk/by-uuid/9e71ce10-2068-4b0e-9a84-ddfeafe6ebaa";
              services = [ "qbittorrent" ];
            };
          };
        };
      };
    };

    nixosModules.qbittorrent = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.qbittorrent = {
        vcpu = 2;
        memorySize = 2560;
        modules = [ self.nixosModules.service-qbittorrent ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.qbittorrent.ip}:${toString port}";
        recommendedProxySettings = true;
      };
    };
  };
}
