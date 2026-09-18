{ inputs, self, ... }:
let
  subdomain = "pass";
  domain = "krsnik.at";
  port = 30080;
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
    nixosModules.service-passbolt =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          self.nixosModules.service-passbolt-filesystem
        ];

        sops = {
          useSystemdActivation = true;
          age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

          secrets = {
            "services/passbolt/nvmeofKey" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/passbolt/nvmeofCtrlKey" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/passbolt/db/password" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/passbolt/email/password" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
          };

          templates = {
            passbolt-db = {
              content = ''
                MYSQL_PASSWORD=${config.sops.placeholder."services/passbolt/db/password"}
              '';
              owner = config.users.users.passbolt.name;
            };

            passbolt = {
              content = ''
                # Database configuration
                DATASOURCES_DEFAULT_PASSWORD=${config.sops.placeholder."services/passbolt/db/password"}

                # Email configuration
                EMAIL_TRANSPORT_DEFAULT_PASSWORD=${config.sops.placeholder."services/passbolt/email/password"}
              '';
              owner = config.users.users.passbolt.name;
            };
          };
        };

        users = {
          users.passbolt = {
            isSystemUser = true;
            description = "Passbolt user";
            group = config.users.groups.passbolt.name;
            linger = true;
            home = "/var/lib/passbolt";
            createHome = true;

            subUidRanges = [
              {
                startUid = 300000;
                count = 65536;
              }
            ];

            subGidRanges = [
              {
                startGid = 300000;
                count = 65536;
              }
            ];
          };

          groups.passbolt = { };
        };

        networking.firewall.allowedTCPPorts = [ port ];

        systemd.services = {
          ${config.virtualisation.oci-containers.containers.passbolt-db.serviceName} = {
            # Don't start if the backing config filesystem is unavailable
            requires = [ "mnt-services-passbolt.mount" ];

            # Wait for it to be ready before starting
            after = [ "mnt-services-passbolt.mount" ];

            # Restart/Stop if the dependency restarts/stops
            bindsTo = [ "mnt-services-passbolt.mount" ];
          };
          ${config.virtualisation.oci-containers.containers.passbolt.serviceName} = {
            # Don't start if the backing config filesystem is unavailable
            requires = [ "mnt-services-passbolt.mount" ];

            # Wait for it to be ready before starting
            after = [ "mnt-services-passbolt.mount" ];

            # Restart/Stop if the dependency restarts/stops
            bindsTo = [ "mnt-services-passbolt.mount" ];
          };
          podman-network-passbolt = {
            description = "Create passbolt network for rootless podman";
            wantedBy = [ "multi-user.target" ];
            before = [
              "${config.virtualisation.oci-containers.containers.passbolt-db.serviceName}.service"
              "${config.virtualisation.oci-containers.containers.passbolt.serviceName}.service"
            ];

            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              User = config.users.users.passbolt.name;
              Group = config.users.groups.passbolt.name;
              Environment = [
                "PATH=/run/wrappers/bin:${pkgs.lib.makeBinPath [ pkgs.podman ]}"
              ];
            };

            script = ''
              if ! '${lib.getExe pkgs.podman}' network exists passbolt-net; then
                '${lib.getExe pkgs.podman}' network create passbolt-net
              fi
            '';
          };
        };

        virtualisation.oci-containers = {
          backend = "podman";
          containers = {
            passbolt-db = {
              podman.user = config.users.users.passbolt.name;

              image = "mariadb:10.11";
              autoStart = true;

              networks = [ "passbolt-net" ];

              environmentFiles = [
                config.sops.templates.passbolt-db.path
              ];

              environment = {
                MYSQL_RANDOM_ROOT_PASSWORD = "true";
                MYSQL_DATABASE = "passbolt";
                MYSQL_USER = "passbolt";
              };

              volumes = [
                "/mnt/services/passbolt/db:/var/lib/mysql:U"
              ];
            };

            passbolt = {
              podman.user = config.users.users.passbolt.name;

              image = "passbolt/passbolt:latest-ce-non-root";
              autoStart = true;

              networks = [ "passbolt-net" ];

              dependsOn = [ "passbolt-db" ];

              ports = [
                "${toString port}:8080/tcp"
              ];

              environment = rec {
                APP_FULL_BASE_URL = "${if public then "https" else "http"}://${subdomain}.${domain}";

                # Database configuration
                DATASOURCES_DEFAULT_HOST = "passbolt-db";
                DATASOURCES_DEFAULT_USERNAME = "passbolt";
                DATASOURCES_DEFAULT_DATABASE = "passbolt";

                # Email configuration
                EMAIL_TRANSPORT_DEFAULT_HOST = "ssl://mail.krsnik.at";
                EMAIL_TRANSPORT_DEFAULT_PORT = "465";
                EMAIL_TRANSPORT_DEFAULT_USERNAME = "passbolt@krsnik.at";
                EMAIL_DEFAULT_FROM_NAME = "krsnik.at Password Service";
                EMAIL_DEFAULT_FROM = EMAIL_TRANSPORT_DEFAULT_USERNAME;

                # Passbolt Settings
                PASSBOLT_EMAIL_VALIDATE_MX = "true";
              };

              environmentFiles = [
                config.sops.templates.passbolt.path
              ];

              cmd = [
                "/usr/bin/wait-for.sh"
                "-t"
                "0"
                "passbolt-db:3306"
                "--"
                "/docker-entrypoint.sh"
              ];

              volumes = [
                "/mnt/services/passbolt/gpg:/etc/passbolt/gpg:U"
                "/mnt/services/passbolt/jwt:/etc/passbolt/jwt:U"
              ];
            };
          };
        };
      };

    nixosModules.service-passbolt-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        "/mnt/services/passbolt" = {
          device = "/dev/disk/by-uuid/6d557030-ef4e-4747-9de6-39fff4d6e055";
          fsType = "ext4";
          options = [
            "nofail"
            "x-systemd.requires=${config.nvme-of.targets.passbolt.serviceName}.service"
            "x-systemd.after=${config.nvme-of.targets.passbolt.serviceName}.service"
          ];
        };
      };

      nvme-of = {
        enable = true;
        targets = {
          passbolt = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:passbolt";
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:32b3bfef-8f26-45c8-8144-00f94e2ab566";
            dhchapSecretFile = config.sops.secrets."services/passbolt/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/passbolt/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/passbolt/nvmeofKey".sopsFileHash
              config.sops.secrets."services/passbolt/nvmeofCtrlKey".sopsFileHash
            ];
          };
        };
      };
    };

    nixosModules.passbolt = {
      imports = [
        self.nixosModules.microvm-services
      ];

      # Give the 'keys' group read access to the decryption key
      systemd.tmpfiles.rules = [
        "f /run/secrets.d/age-keys.txt 0640 root keys"
      ];

      # Allow the microvm QEMU process to read the sops-nix age key
      systemd.services."microvm@passbolt".serviceConfig.SupplementaryGroups = [ "keys" ];

      microvm-services = {
        passbolt = {
          memorySize = 1024;
          mac = "02:00:00:00:00:02";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-passbolt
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

          locations."/" = {
            proxyPass = "http://${self.inventory.passbolt.ip}:${toString port}";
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

      cloudns.settings.api.${config.sops.secrets.cloudflare-api-key.path}.${domain} = [ subdomain ];
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.homebase.ip;
    };
  };
}
