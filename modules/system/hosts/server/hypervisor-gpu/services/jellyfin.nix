{ inputs, self, ... }:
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
          inputs.sops-nix.nixosModules.default
          self.nixosModules.hypervisor-gpu-hardware-configuration
          self.nixosModules.jellyfin-filesystem
          self.nixosModules.reverse-proxy-vhosts
        ];

        nixpkgs.overlays = [ self.overlays.unstable ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
        };

        networking.firewall.allowedTCPPorts = [ port ];

        # A library scan against empty media paths can prune items and their metadata,
        # so require the mounts instead of merely ordering after them.
        # RequiresMountsFor derives the mount units from the paths and adds both Requires= and After=.
        systemd.services.jellyfin.unitConfig.RequiresMountsFor = lib.filter (lib.hasPrefix "/media/") (
          builtins.attrNames config.fileSystems
        );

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

        warnings = lib.optional (lib.versionAtLeast pkgs.jellyfin.version "12.4") "jellyfin.nix: stable jellyfin is ${pkgs.jellyfin.version} (>= 12.4), drop the pkgs.unstable.jellyfin override.";

        services.jellyfin = {
          enable = true;

          package = pkgs.unstable.jellyfin;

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

    nixosModules.jellyfin-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        "/media/Anime" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Anime";
          fsType = "nfs";
        };
        "/media/Movies" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Movies";
          fsType = "nfs";
        };
        "/media/Music" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Music";
          fsType = "nfs";
        };
        "/media/Shows" = {
          device = "${self.inventory.nas.ip}:/mnt/TITAN/Media/Shows";
          fsType = "nfs";
        };
        "/media/YouTube" = {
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
