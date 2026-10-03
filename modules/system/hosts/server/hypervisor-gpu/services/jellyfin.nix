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
          self.nixosModules.filesystem
        ];

        nixpkgs.overlays = [ self.overlays.unstable ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
          secrets."services/jellyfin/nvmeofKey" = { };
          secrets."services/jellyfin/nvmeofCtrlKey" = { };
        };

        networking.firewall.allowedTCPPorts = [ port ];

        # NOTE: The jellyfin module's rules live under the NVMe-oF-backed mounts,
        # so the normal early-boot tmpfiles pass applies them to the ephemeral root and they are gone once the mounts land.
        # They must be re-processed afterwards.
        systemd.services.jellyfin-tmpfiles = {
          description = "Re-process tmpfiles rules for the jellyfin state directories";
          requires = [
            "var-lib-jellyfin.mount"
          ];
          after = [
            "var-lib-jellyfin.mount"
          ];
          requiredBy = [
            "jellyfin.service"
          ];
          before = [
            "jellyfin.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # Runs as root: the rules chown/chmod to jellyfin, which the services themselves cannot do from their own User= context.
            ExecStart = ''
              ${config.systemd.package}/bin/systemd-tmpfiles --create ${
                with builtins;
                concatStringsSep " " (
                  map (name: "--prefix=${name}") (attrNames config.systemd.tmpfiles.settings.jellyfinDirs)
                )
              }
            '';
          };
        };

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
      };

    nixosModules.filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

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
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:fbfd481d-3f94-49a8-ae86-5ffd7fe62572";
            dhchapSecretFile = config.sops.secrets."services/jellyfin/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/jellyfin/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/jellyfin/nvmeofKey".sopsFileHash
              config.sops.secrets."services/jellyfin/nvmeofCtrlKey".sopsFileHash
            ];

            mounts.${config.services.jellyfin.dataDir} = {
              device = "/dev/disk/by-uuid/3155dddc-dd0e-4a4d-97cc-9478c66e9e53";
              # The hypervisor is not dedicated to jellyfin - it runs every other
              # microvm too, so a missing media volume must not hold up its boot.
              nofail = true;
            };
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
              proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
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
              proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}/web/index.html";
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
              proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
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
