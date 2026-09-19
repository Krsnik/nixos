{ inputs, self, ... }:
let
  domain = "krsnik.at";

  webSubdomain = "notes";
  webPort = 8080;

  syncSubdomain = "sync.${webSubdomain}";
  syncPort = 8081;

  publishSubdomain = "blog";
  publishPort = 8082;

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
    nixosModules.service-logseq = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.service-logseq-filesystem
      ];

      sops = {
        useSystemdActivation = true;
        age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

        secrets = {
          "services/logseq/nvmeofKey" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
          "services/logseq/nvmeofCtrlKey" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
        };
      };

      users = {
        users.logseq = {
          isSystemUser = true;
          description = "Logseq user";
          group = config.users.groups.logseq.name;
          linger = true;
          home = "/var/lib/logseq";
          createHome = true;

          subUidRanges = [
            {
              startUid = 400000;
              count = 65536;
            }
          ];

          subGidRanges = [
            {
              startGid = 400000;
              count = 65536;
            }
          ];
        };

        groups.logseq = { };
      };

      networking.firewall.allowedTCPPorts = [
        webPort
        syncPort
        publishPort
      ];

      systemd.services = {
        ${config.virtualisation.oci-containers.containers.logseq-sync-worker.serviceName} = {
          # Don't start if the backing config filesystem is unavailable
          requires = [ "mnt-services-logseq.mount" ];

          # Wait for it to be ready before starting
          after = [ "mnt-services-logseq.mount" ];

          # Restart/Stop if the dependency restarts/stops
          bindsTo = [ "mnt-services-logseq.mount" ];
        };
        ${config.virtualisation.oci-containers.containers.logseq-publish.serviceName} = {
          # Don't start if the backing config filesystem is unavailable
          requires = [ "mnt-services-logseq.mount" ];

          # Wait for it to be ready before starting
          after = [ "mnt-services-logseq.mount" ];

          # Restart/Stop if the dependency restarts/stops
          bindsTo = [ "mnt-services-logseq.mount" ];
        };
      };

      virtualisation.oci-containers = {
        backend = "podman";
        containers = {
          logseq-web = {
            podman.user = config.users.users.logseq.name;

            image = "ghcr.io/yshalsager/logseq-selfhost-web:latest";
            autoStart = true;

            ports = [
              "${toString webPort}:8080/tcp"
            ];

            extraOptions = [
              "--cap-drop=ALL"
              "--security-opt=no-new-privileges=true"
            ];
          };

          logseq-sync-worker = {
            podman.user = config.users.users.logseq.name;

            image = "ghcr.io/yshalsager/logseq-selfhost-sync-worker:latest";
            autoStart = true;

            ports = [
              "${toString syncPort}:8787/tcp"
            ];

            volumes = [
              "/mnt/services/logseq/sync:/data:U"
            ];

            extraOptions = [
              "--cap-drop=ALL"
              "--security-opt=no-new-privileges=true"
            ];
          };

          logseq-publish = {
            podman.user = config.users.users.logseq.name;

            image = "ghcr.io/yshalsager/logseq-selfhost-publish:latest";
            autoStart = true;

            ports = [
              "${toString publishPort}:8787/tcp"
            ];

            # Required by the publish worker for Cognito JWT validation and
            # local R2 signing behavior used by transit-related endpoints.
            environment = {
              # Logseq Cognito values used for JWT validation
              COGNITO_ISSUER = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_dtagLnju8";
              COGNITO_CLIENT_ID = "69cs1lgme7p8kbgld8n5kseii6";
              COGNITO_JWKS_URL = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_dtagLnju8/.well-known/jwks.json";

              # Local R2 signing placeholders. Rendered public pages and assets are served
              # through the worker. The /pages/:graph/:page/transit route still returns a
              # Cloudflare-style presigned URL, so these values are intentionally local-only.
              R2_ACCOUNT_ID = "local";
              R2_BUCKET = "logseq-publish-local";
              R2_ACCESS_KEY_ID = "local";
              R2_SECRET_ACCESS_KEY = "local";

              # Wrangler local runtime settings
              CLOUDFLARE_INCLUDE_PROCESS_ENV = "true";
              WRANGLER_LOG = "info";
            };

            volumes = [
              "/mnt/services/logseq/publish:/data:U"
            ];

            extraOptions = [
              "--cap-drop=ALL"
              "--security-opt=no-new-privileges=true"
            ];
          };
        };
      };
    };

    nixosModules.service-logseq-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        "/mnt/services/logseq" = {
          device = "/dev/disk/by-uuid/8d02e252-16eb-4925-a184-7ae45f052fe4";
          fsType = "ext4";
          options = [
            "nofail"
            "x-systemd.requires=${config.nvme-of.targets.logseq.serviceName}.service"
            "x-systemd.after=${config.nvme-of.targets.logseq.serviceName}.service"
          ];
        };
      };

      nvme-of = {
        enable = true;
        targets = {
          logseq = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:logseq";
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:42bf9084-4ef0-4b2a-a48b-86d811451b27";
            dhchapSecretFile = config.sops.secrets."services/logseq/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/logseq/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/logseq/nvmeofKey".sopsFileHash
              config.sops.secrets."services/logseq/nvmeofCtrlKey".sopsFileHash
            ];
          };
        };
      };
    };

    nixosModules.logseq = {
      imports = [
        self.nixosModules.microvm-services
      ];

      # Give the 'keys' group read access to the decryption key
      systemd.tmpfiles.rules = [
        "f /run/secrets.d/age-keys.txt 0640 root keys"
      ];

      # Allow the microvm QEMU process to read the sops-nix age key
      systemd.services."microvm@logseq".serviceConfig.SupplementaryGroups = [ "keys" ];

      microvm-services = {
        logseq = {
          memorySize = 2560;
          mac = "02:00:00:00:00:03";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-logseq
          ];
          volumes = {
            tmp-var = {
              mountPoint = "/var";
              size = 5 * 1024;
            };
          };
          credentialFiles = {
            SOPS_AGE_KEY = "/run/secrets.d/age-keys.txt";
          };
        };
      };
    };

    nixosModules."${webSubdomain}.${domain}" = { config, lib, ... }: {
      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${webSubdomain}.${domain}".listen;

      security.acme = lib.mkIf public {
        acceptTerms = true;
        defaults.email = "acme@krsnik.at";
      };

      services.nginx = {
        enable = true;

        virtualHosts."${webSubdomain}.${domain}" = {
          inherit listen;

          forceSSL = public;
          enableACME = public;

          locations."/" = {
            proxyPass = "http://${self.inventory.logseq.ip}:${toString webPort}";
            recommendedProxySettings = true;
          };

          extraConfig = ''
            client_max_body_size 0M;
            ${builtins.foldl' (x: y: x + y + ";\n") "" (
              builtins.map (x: "allow " + x) self.inventory.privateSubnets
            )}
            ${if !public then "deny all;" else ""}
          '';
        };
      };
    };

    nixosModules."${syncSubdomain}.${domain}" = { config, lib, ... }: {
      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${syncSubdomain}.${domain}".listen;

      security.acme = lib.mkIf public {
        acceptTerms = true;
        defaults.email = "acme@krsnik.at";
      };

      services.nginx = {
        enable = true;

        virtualHosts."${syncSubdomain}.${domain}" = {
          inherit listen;

          forceSSL = public;
          enableACME = public;

          locations = {
            # Workaround: snapshot/download can return an http snapshot/stream URL when
            # upstream sees plain HTTP behind the proxy, which triggers mixed-content
            # blocking in the browser. Rewrite it to https at the edge.
            "~ ^/sync/.*/snapshot/download$" = {
              proxyPass = "http://${self.inventory.logseq.ip}:${toString syncPort}";
              recommendedProxySettings = true;
              extraConfig = ''
                proxy_set_header Accept-Encoding "";
                sub_filter_types application/json;
                sub_filter_once off;
                sub_filter "http://${syncSubdomain}.${domain}/sync/" "https://${syncSubdomain}.${domain}/sync/";
              '';
            };

            "/" = {
              proxyPass = "http://${self.inventory.logseq.ip}:${toString syncPort}";
              recommendedProxySettings = true;
              extraConfig = ''
                proxy_http_version 1.1;
                proxy_set_header Upgrade $http_upgrade;
                proxy_set_header Connection "upgrade";
                proxy_read_timeout 3600s;
                proxy_send_timeout 3600s;
                proxy_buffering off;
                proxy_request_buffering off;
              '';
            };
          };

          extraConfig = ''
            client_max_body_size 0M;
            ${builtins.foldl' (x: y: x + y + ";\n") "" (
              builtins.map (x: "allow " + x) self.inventory.privateSubnets
            )}
            ${if !public then "deny all;" else ""}
          '';
        };
      };
    };

    nixosModules."${publishSubdomain}.${domain}" = { config, lib, ... }: {
      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${publishSubdomain}.${domain}".listen;

      security.acme = lib.mkIf public {
        acceptTerms = true;
        defaults.email = "acme@krsnik.at";
      };

      services.nginx = {
        enable = true;

        virtualHosts."${publishSubdomain}.${domain}" = {
          inherit listen;

          forceSSL = public;
          enableACME = public;

          locations."/" = {
            proxyPass = "http://${self.inventory.logseq.ip}:${toString publishPort}";
            recommendedProxySettings = true;
          };

          extraConfig = ''
            client_max_body_size 0M;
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

      cloudns.settings.api.${config.sops.secrets.cloudflare-api-key.path}.${domain} = [
        webSubdomain
        syncSubdomain
        publishSubdomain
      ];
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping = {
        "${webSubdomain}.${domain}" = self.inventory.homebase.ip;
        "${syncSubdomain}.${domain}" = self.inventory.homebase.ip;
        "${publishSubdomain}.${domain}" = self.inventory.homebase.ip;
      };
    };
  };
}
