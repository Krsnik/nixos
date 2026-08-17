{ self, config, ... }: {
  flake = {
    nixosModules.jellyfin = {
      imports = [
        self.nixosModules.filesystem
      ];

      networking.firewall = {
        allowedTCPPorts = [ 8096 ];
      };

      # Docker daemon
      virtualisation.docker.enable = true;

      # Declarative containers (managed by systemd)
      virtualisation.oci-containers = {
        backend = "docker";
        containers = {
          jellyfin = {
            image = "jellyfin/jellyfin:latest";
            autoStart = true;

            user = "999:999";

            ports = [
              "8096:8096/tcp"
            ];

            environment = {
              JELLYFIN_CACHE_DIR = "/cache";
            };

            volumes = [
              # TODO: cache directory persist on restart
              # cachePath = "/mnt/.ix-apps/app_mounts/jellyfin/cache";

              # Config #
              "/mnt/services/jellyfin:/config"
              # Media #
              "/mnt/media/Anime:/media/Anime:ro"
              "/mnt/media/Movies:/media/Movies:ro"
              "/mnt/media/Music:/media/Music:ro"
              "/mnt/media/Shows:/media/Shows:ro"
              "/mnt/media/YouTube:/media/YouTube:ro"
            ];

            environment = {
              TZ = "Europe/Vienna";
            };

            # For NVIDIA GPU access (with nvidia runtime configured on host)
            extraOptions = [
              "--device=nvidia.com/gpu=all"
            ];
          };
        };
      };
    };

    nixosModules.filesystem = {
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
          device = "${config.flake.inventory.nas.ip}:/mnt/TITAN/Media/Anime";
          fsType = "nfs";
        };
        "/mnt/media/Movies" = {
          device = "${config.flake.inventory.nas.ip}:/mnt/TITAN/Media/Movies";
          fsType = "nfs";
        };
        "/mnt/media/Music" = {
          device = "${config.flake.inventory.nas.ip}:/mnt/TITAN/Media/Music";
          fsType = "nfs";
        };
        "/mnt/media/Shows" = {
          device = "${config.flake.inventory.nas.ip}:/mnt/TITAN/Media/Shows";
          fsType = "nfs";
        };
        "/mnt/media/YouTube" = {
          device = "${config.flake.inventory.nas.ip}:/mnt/TITAN/Media/YouTube";
          fsType = "nfs";
        };
      };

      nvme-of = {
        enable = true;

        address = config.flake.inventory.nas.ip;
        targets = [
          {
            name = "jellyfin";
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:jellyfin";
          }
        ];
      };
    };

    nixosModules.hypervisor-gpu = { config, ... }: {
      imports = [
        self.nixosModules.unfree
      ];

      allowedUnfreePackageNames = [
        "nvidia-x11"
        "nvidia-settings"
        "nvidia-kernel-modules"
      ];

      hardware.graphics.enable = true;
      hardware.nvidia-container-toolkit.enable = true;
      services.xserver.videoDrivers = [ "nvidia" ];

      hardware.nvidia = {
        open = false;
        branch = "legacy_580";
        modesetting.enable = true;
      };
    };
  };
}
