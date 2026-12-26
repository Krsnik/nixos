{ self, ... }: {
  flake = {
    # On hypervisor-gpu: it transcodes with the GPU only that host has.
    nixosModules.jellyfin = self.lib.sandbox "jellyfin" (
      { config, guest, ... }: {
        runtime = "host";

        expose.theater = {
          port = 8096;
          public = true;
          # https://jellyfin.org/docs/general/post-install/networking/reverse-proxy/nginx
          # recommendedProxySettings sets the guide's forwarding headers.
          vhost = {
            locations."/".extraConfig = "proxy_buffering off;";
            locations."/socket" = {
              proxyPass = "http://${config.address}:${toString config.expose.theater.port}";
              recommendedProxySettings = true;
              proxyWebsockets = true;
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

        persist.volume = {
          uuid = "3155dddc-dd0e-4a4d-97cc-9478c66e9e53";
          mountPoint = guest.services.jellyfin.dataDir;
          services = [ "jellyfin" ];
          # The host runs other services too, so a missing volume must not hold up its boot.
          nofail = true;
        };

        nixos =
          {
            config,
            lib,
            pkgs,
            sandbox,
            ...
          }:
          let
            inherit (sandbox.expose.theater) port;
          in
          {
            imports = [
              self.nixosModules.hypervisor-gpu-nvidia
              self.nixosModules.media-group
            ];

            # /metrics is off by default, and only system.xml switches it on: the dashboard has no setting for it and the
            # module doesn't manage that file. Switch just that line on before every start; the rest stays Jellyfin's.
            systemd.services.jellyfin.preStart = ''
              system=${config.services.jellyfin.configDir}/system.xml
              if [ -f "$system" ]; then
                sed -i 's|<EnableMetrics>false</EnableMetrics>|<EnableMetrics>true</EnableMetrics>|' "$system"
              fi
            '';
            # On the web port: the vhost hides it while the monitoring server runs (sandbox).
            monitoring.scrape = lib.mkIf config.monitoring.serverEnabled { jellyfin.port = port; };

            # radarr, sonarr and qbittorrent create the library's files for the media group only (docs/services/media.md).
            users = {
              users.jellyfin = {
                inherit (self.inventory.ids.jellyfin) uid;
                extraGroups = [ "media" ];
              };
              groups.jellyfin.gid = self.inventory.ids.jellyfin.gid;
            };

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
          };
      }
    );
  };
}
