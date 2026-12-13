{ inputs, self, ... }:
let
  subdomain = "prowlarr";
  domain = "krsnik.at";
  port = 9696;
in
{
  flake = {
    nixosModules.service-prowlarr = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.monitoring-exportarr
        self.nixosModules.firewall-from
        self.nixosModules.vpn-gateway-client
        self.nixosModules.service-prowlarr-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/prowlarr.sops.yaml";
        secrets = {
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
        };
      };

      topology.self.services.prowlarr.name = "Prowlarr";

      # Only homebase's reverse proxy (firewall-from): everything else, the other apps included, goes through the domain.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

      # A fixed user instead of upstream's DynamicUser: the state is on a persistent volume, while the IDs of a
      # dynamic user (and of one without a fixed uid, since the VM's root is ephemeral) can change between boots.
      users = {
        users.prowlarr = {
          isSystemUser = true;
          uid = self.inventory.ids.prowlarr.uid;
          group = "prowlarr";
        };
        groups.prowlarr.gid = self.inventory.ids.prowlarr.uid;
      };

      systemd.services.prowlarr.serviceConfig = {
        DynamicUser = lib.mkForce false;
        User = "prowlarr";
        Group = "prowlarr";
      };

      services.prowlarr = {
        enable = true;
        settings.server.port = port;
      };

      monitoring.exportarr = {
        app = "prowlarr";
        url = "http://127.0.0.1:${toString port}";
        configFile = "${config.services.prowlarr.dataDir}/config.xml";
      };
    };

    nixosModules.service-prowlarr-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:b0aff4b7-06a1-4fbd-9c7c-fe26f766ebd4";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          prowlarr = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:prowlarr";

            mounts.${config.services.prowlarr.dataDir} = {
              device = "/dev/disk/by-uuid/9a1b3871-ed01-4175-93b8-a9824b8cb609";
              services = [ "prowlarr" ];
            };
          };
        };
      };
    };

    nixosModules.prowlarr = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.prowlarr = {
        memorySize = 1024;
        modules = [ self.nixosModules.service-prowlarr ];
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.prowlarr.ip}:${toString port}";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        # Radarr and Sonarr search through here. A search through FlareSolverr takes longer than nginx's default 60s,
        # and every 504 counts as a failure of the indexer, which they then disable for a while.
        extraConfig = "proxy_read_timeout 120s;";
      };
    };
  };
}
