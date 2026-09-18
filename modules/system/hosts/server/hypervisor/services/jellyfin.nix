{ inputs, self, ... }:
let
  subdomain = "theater";
  domain = "krsnik.at";
  port = 8096;
  public = true;

  httpConfig = [
    {
      addr = "0.0.0.0";
      port = 80;
    }
  ];
  httpsConfig = [
    {
      addr = "0.0.0.0";
      port = 443;
      ssl = true;
    }
  ];
  listen = httpConfig ++ (if public then httpsConfig else [ ]);
in
{
  flake = {
    nixosModules.jellyfin = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.hypervisor-gpu
        self.nixosModules.filesystem
      ];

      sops = {
        useSystemdActivation = true;

        secrets."services/jellyfin/nvmeofKey" = {
          sopsFile = "${self}/secrets/hypervisor.sops.yaml";
        };
        secrets."services/jellyfin/nvmeofCtrlKey" = {
          sopsFile = "${self}/secrets/hypervisor.sops.yaml";
        };
      };

      users = {
        users.jellyfin = {
          isSystemUser = true;
          description = "Jellyfin user";
          group = config.users.groups.jellyfin.name;
          linger = true;
          home = "/var/lib/jellyfin";
          createHome = true;

          subUidRanges = [
            {
              startUid = 100000;
              count = 65536;
            }
          ];

          subGidRanges = [
            {
              startGid = 100000;
              count = 65536;
            }
          ];
        };

        groups.jellyfin = { };
      };

      networking.firewall.allowedTCPPorts = [ port ];

      systemd.services.${config.virtualisation.oci-containers.containers.jellyfin.serviceName} = {
        # Don't start if the backing config filesystem is unavailable
        requires = [ "mnt-services-jellyfin.mount" ];

        # Wait for it to be ready before starting
        after = [ "mnt-services-jellyfin.mount" ];

        # Restart/Stop if the dependency restarts/stops
        bindsTo = [ "mnt-services-jellyfin.mount" ];
      };

      virtualisation.oci-containers = {
        backend = "podman";
        containers = {
          jellyfin = {
            podman.user = config.users.users.jellyfin.name;

            image = "jellyfin/jellyfin:latest";
            autoStart = true;

            user = "${config.users.users.jellyfin.name}:${config.users.users.jellyfin.group}";

            ports = [
              "8096:8096/tcp"
            ];

            environment = {
              JELLYFIN_CACHE_DIR = "/cache";
              TZ = "Europe/Vienna";
            };

            volumes = [
              # Config #
              "/mnt/services/jellyfin:/config"
              # Media #
              "/mnt/media/Anime:/media/Anime:ro"
              "/mnt/media/Movies:/media/Movies:ro"
              "/mnt/media/Music:/media/Music:ro"
              "/mnt/media/Shows:/media/Shows:ro"
              "/mnt/media/YouTube:/media/YouTube:ro"
            ];

            extraOptions = [
              "--userns=keep-id"
              "--device=nvidia.com/gpu=0"
            ];
          };
        };
      };
    };

    nixosModules.filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        "/mnt/services/jellyfin" = {
          device = "/dev/disk/by-uuid/3155dddc-dd0e-4a4d-97cc-9478c66e9e53";
          fsType = "ext4";
          options = [
            "nofail"
            "x-systemd.requires=${config.nvme-of.targets.jellyfin.serviceName}.service"
            "x-systemd.after=${config.nvme-of.targets.jellyfin.serviceName}.service"
          ];
        };
        "/mnt/media/Anime" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Anime";
          fsType = "nfs";
        };
        "/mnt/media/Movies" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Movies";
          fsType = "nfs";
        };
        "/mnt/media/Music" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Music";
          fsType = "nfs";
        };
        "/mnt/media/Shows" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Shows";
          fsType = "nfs";
        };
        "/mnt/media/YouTube" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/YouTube";
          fsType = "nfs";
        };
      };

      nvme-of = {
        enable = true;
        targets = {
          jellyfin = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:jellyfin";
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:fbfd481d-3f94-49a8-ae86-5ffd7fe62572";
            dhchapSecretFile = config.sops.secrets."services/jellyfin/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/jellyfin/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/jellyfin/nvmeofKey".sopsFileHash
              config.sops.secrets."services/jellyfin/nvmeofCtrlKey".sopsFileHash
            ];
          };
        };
      };
    };

    nixosModules."${subdomain}.${domain}" = { config, lib, ... }: {
      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${subdomain}.${domain}".listen;

      security.acme = lib.mkIf public {
        acceptTerms = true;
        defaults.email = "acme@krsnik.at";
      };

      services.nginx = {
        enable = true;

        virtualHosts."${subdomain}.${domain}" = {
          inherit listen;

          forceSSL = public;
          enableACME = public;

          locations = {
            "= /" = {
              return = "302 http://$host/web/";
            };

            "/" = {
              proxyPass = "http://${self.inventory.hypervisor.ip}:${toString port}";
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Protocol $scheme;
                proxy_set_header X-Forwarded-Host $http_host;

                proxy_buffering off;
              '';
            };

            # location block for /web - This is purely for aesthetics so /web/#!/ works instead of having to go to /web/index.html/#!/
            "= /web/" = {
              proxyPass = "http://${self.inventory.hypervisor.ip}:${toString port}/web/index.html";
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Protocol $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
              '';
            };
            "/socket" = {
              proxyPass = "http://${self.inventory.hypervisor.ip}:${toString port}";
              extraConfig = ''
                proxy_http_version 1.1;
                proxy_set_header Upgrade $http_upgrade;
                proxy_set_header Connection "upgrade";
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Protocol $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
              '';
            };
          };

          extraConfig = ''
            client_max_body_size 20M;

            add_header X-Frame-Options "SAMEORIGIN";
            add_header X-XSS-Protection "1; mode=block";
            add_header X-Content-Type-Options "nosniff";
            ${builtins.foldl' (x: y: x + y + ";\n") "" (
              builtins.map (x: "allow " + x) self.inventory.privateSubnets
            )}
            ${if !public then "deny all;" else ""}
          '';
        };
      };
    };

    nixosModules.cloudns = { config, ... }: {
      imports = [
        inputs.cloudns.nixosModules.default
      ];

      cloudns.settings.api.${config.sops.secrets.cloudflare-api-key.path}.${domain} = [ subdomain ];
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.homebase.ip;
    };
  };
}
