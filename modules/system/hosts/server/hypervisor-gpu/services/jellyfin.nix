{ self, ... }:
let
  subdomain = "theater";
  domain = "krsnik.at";
  port = 8096;
  public = true;

in
{
  flake = {
    nixosModules.jellyfin =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          self.nixosModules.firewall-from
          self.nixosModules.hypervisor-gpu-hardware-configuration
          self.nixosModules.jellyfin-filesystem
          self.nixosModules.reverse-proxy-vhosts
          self.nixosModules.monitored
        ];

        # Only for homebase's reverse proxy (firewall-from).
        networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

        # /metrics is off by default, and only system.xml switches it on: the dashboard has no setting for it and the
        # module doesn't manage that file. Switch just that line on before every start; the rest stays Jellyfin's.
        systemd.services.jellyfin.preStart = ''
          system=${config.services.jellyfin.configDir}/system.xml
          if [ -f "$system" ]; then
            sed -i 's|<EnableMetrics>false</EnableMetrics>|<EnableMetrics>true</EnableMetrics>|' "$system"
          fi
        '';
        monitoring.scrape.jellyfin.port = port;

        # radarr, sonarr and qbittorrent create the library's files for the media group only (docs/services/media.md).
        users.users.jellyfin.extraGroups = [ "media" ];

        # NVENC talks to the nvidia character devices, not the DRI render node,
        # and setting any DeviceAllow implies DevicePolicy=closed.
        # The upstream module allows only hardwareAcceleration.device,
        # so CUDA init fails (ffmpeg exit 187).
        # Device groups rather than paths, as in nixpkgs' ollama/open-webui modules:
        # they match by device class, so no GPU index is baked in.
        systemd.services.jellyfin.serviceConfig.DeviceAllow = [
          "char-nvidiactl"
          "char-nvidia-caps"
          "char-nvidia-frontend"
          "char-nvidia-uvm"
        ];

        services.jellyfin = {
          enable = true;

          cacheDir = "${config.services.jellyfin.dataDir}/cache";

          hardwareAcceleration = {
            enable = true;
            type = "nvenc";
            device = "/dev/dri/renderD128";
          };

          transcoding.enableHardwareEncoding = true;
        };

        reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
          inherit public;
          topologyService = "jellyfin";

          # https://jellyfin.org/docs/general/post-install/networking/reverse-proxy/nginx
          # recommendedProxySettings sets the guide's forwarding headers.
          locations = {
            "/" = {
              proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
              recommendedProxySettings = true;
              extraConfig = "proxy_buffering off;";
            };

            "/socket" = {
              proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
              recommendedProxySettings = true;
              proxyWebsockets = true;
            };

            # Only for the monitoring server, which scrapes jellyfin directly.
            "= /metrics".return = "404";
          };

          extraConfig = ''
            client_max_body_size 20M;

            add_header X-Content-Type-Options "nosniff";
            add_header Permissions-Policy "accelerometer=(), ambient-light-sensor=(), battery=(), bluetooth=(), camera=(), clipboard-read=(), display-capture=(), document-domain=(), encrypted-media=(), gamepad=(), geolocation=(), gyroscope=(), hid=(), idle-detection=(), interest-cohort=(), keyboard-map=(), local-fonts=(), magnetometer=(), microphone=(), payment=(), publickey-credentials-get=(), serial=(), sync-xhr=(), usb=(), xr-spatial-tracking=()";
            # The guide's CSP, plus KefinTweaks (loaded via JavaScript Injector):
            # - scripts only from the KefinTweaks author's jsDelivr path, since scripts run with the user's session;
            # - stylesheets and fonts from any https host, since its skins come from many authors and pull in web fonts;
            # - its update check against the GitHub API;
            # - the IMDb Top 250 list its home screen banner is built from.
            add_header Content-Security-Policy "default-src https: data: blob: ; img-src 'self' https://* data: blob: ; style-src 'self' 'unsafe-inline' https:; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval' https://www.gstatic.com https://www.youtube.com https://cdn.jsdelivr.net/gh/ranaldsgift/ blob:; worker-src 'self' blob:; connect-src 'self' https://cdn.jsdelivr.net/gh/ranaldsgift/ https://api.github.com/repos/ranaldsgift/ https://raw.githubusercontent.com/theapache64/top250/; object-src 'none'; font-src 'self' https: data:";
          '';
        };
      };

    nixosModules.jellyfin-filesystem = { config, lib, ... }: {
      imports = [
        self.nixosModules.media-group
        self.nixosModules.nvme-of
        self.nixosModules.shared-volumes
      ];

      # Read-only: the library belongs to radarr and sonarr.
      # The services: a library scan against empty media paths can prune items and their metadata,
      # so jellyfin requires the mounts instead of merely ordering after them.
      shared-volumes.mounts =
        lib.mapAttrs'
          (
            directory: volume:
            lib.nameValuePair "/media/${directory}" {
              inherit volume;
              subPath = directory;
              readOnly = true;
              services = [ "jellyfin" ];
            }
          )
          {
            # What radarr and sonarr manage.
            Anime = "managed";
            Movies = "managed";
            Shows = "managed";
            # Curated by hand.
            Music = "media";
          };

      nvme-of = {
        enable = true;
        targets = {
          jellyfin = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:jellyfin";

            mounts.${config.services.jellyfin.dataDir} = {
              device = "/dev/disk/by-uuid/3155dddc-dd0e-4a4d-97cc-9478c66e9e53";
              services = [ "jellyfin" ];
              # The hypervisor is not dedicated to jellyfin - it runs every other
              # microvm too, so a missing media volume must not hold up its boot.
              nofail = true;
            };
          };
        };
      };
    };
  };
}
