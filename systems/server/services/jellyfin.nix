{
  animePath,
  moviesPath,
  musicPath,
  showsPath,
  youtubePath,
  configPath,
  # cachePath = "/mnt/.ix-apps/app_mounts/jellyfin/cache"; # TODO: cache directory persist on restart
}:
{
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

        user = "568:568";

        ports = [
          "8096:8096/tcp"
        ];

        environment = {
          JELLYFIN_CACHE_DIR = "/cache";
        };

        volumes = [
          # # Cache #
          # "${cachePath}:/cache"
          # Config #
          "${configPath}:/config"
          # Media #
          "${animePath}:/media/Anime:ro"
          "${moviesPath}:/media/Movies:ro"
          "${musicPath}:/media/Music:ro"
          "${showsPath}:/media/Shows:ro"
          "${youtubePath}:/media/YouTube:ro"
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
}
