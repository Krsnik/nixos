{ self, ... }: {
  flake = {
    nixosModules.jellyfin = { config, ... }: {
      imports = [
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

      # TODO: ensure config director is owned by the jellyfin user
      # systemd.tmpfiles.rules = [
      #   "f /run/secrets.d/age-keys.txt 0640 root keys"
      # ];

      networking.firewall = {
        allowedTCPPorts = [ 8096 ];
      };

      systemd.services.${config.virtualisation.oci-containers.containers.jellyfin.serviceName} = {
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
          options = [ "nofail" ];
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

      nvme-of.targets = {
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
}
