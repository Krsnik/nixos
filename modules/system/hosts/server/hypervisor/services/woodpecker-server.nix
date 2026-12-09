{ inputs, self, ... }:
let
  subdomain = "ci";
  domain = "krsnik.at";
  port = 8000;
  grpc_port = 9000;
  public = true;

in
{
  flake = {
    nixosModules.service-woodpecker-server = { config, lib, ... }: {
      topology.self.services.woodpecker-server.name = "Woodpecker";

      imports = [
        self.nixosModules.firewall-from
        inputs.sops-nix.nixosModules.default
        self.nixosModules.service-woodpecker-server-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/woodpecker-server.sops.yaml";
        secrets = {
          # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          forgejo-secret = { };
        };

        templates.woodpecker-server = {
          content = ''
            WOODPECKER_FORGEJO_SECRET=${config.sops.placeholder.forgejo-secret}
          '';
        };
      };

      # The UI only for homebase's reverse proxy, the agents' gRPC only for the agents' VM (firewall-from).
      networking.firewall.allowedTCPPortsFrom = {
        ${self.inventory.homebase.ip} = [ port ];
        ${self.inventory.woodpecker-agents.ip} = [ grpc_port ];
      };

      users = {
        users.woodpecker = {
          isSystemUser = true;
          group = config.users.groups.woodpecker.name;
        };

        groups.woodpecker = { };
      };

      # DynamicUser's allocated UID doesn't survive a reboot on this impermanent root, so ownership of the
      # NVMe-oF-backed state dir would drift every boot. Run as a fixed user instead; systemd's StateDirectory=
      # handling re-chowns it to that fixed user on every start, and implicitly orders the service after the mount.
      systemd.services.woodpecker-server.serviceConfig = {
        DynamicUser = lib.mkForce false;
        User = config.users.users.woodpecker.name;
        Group = config.users.groups.woodpecker.name;
      };

      services.woodpecker-server = {
        enable = true;

        environment = {
          WOODPECKER_OPEN = "true";
          WOODPECKER_ADMIN = "kristian";

          WOODPECKER_HOST = "https://${subdomain}.${domain}";
          SERVER_ADDR = ":${toString port}";
          GRPC_ADDR = ":${toString grpc_port}";

          WOODPECKER_FORGEJO = "true";
          WOODPECKER_FORGEJO_URL = lib.removeSuffix "/" (self.lib.configOf "forgejo")
          .services.forgejo.settings.server.ROOT_URL;
          WOODPECKER_FORGEJO_CLIENT = "79e01a33-1e03-47ab-abc7-4863a547e8c8";
        };

        environmentFile = [ config.sops.templates.woodpecker-server.path ];
      };
    };

    nixosModules.service-woodpecker-server-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:58fb58c6-7177-4f5f-b37f-5d6b79d55daa";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          woodpecker-server = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:woodpecker-server";

            mounts."/var/lib/woodpecker-server" = {
              device = "/dev/disk/by-uuid/e3d2a097-4733-40c6-8fe2-c651e84f86fe";
              services = [ "woodpecker-server" ];
            };
          };
        };
      };
    };

    nixosModules.woodpecker-server = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services = {
        woodpecker-server = {
          memorySize = 1024;
          modules = [
            self.nixosModules.service-woodpecker-server
          ];
        };
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        inherit public;
        topologyService = "woodpecker-server";

        locations."/" = {
          proxyPass = "http://${self.inventory.woodpecker-server.ip}:${toString port}";
          recommendedProxySettings = true;
        };

        extraConfig = ''
          client_max_body_size 0M;
        '';
      };
    };
  };
}
