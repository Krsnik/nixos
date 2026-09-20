{ inputs, self, ... }:
let
  subdomain = "git";
  domain = "krsnik.at";
  port = 3000;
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
    nixosModules.service-forgejo =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          self.nixosModules.service-forgejo-filesystem
        ];

        sops = {
          useSystemdActivation = true;
          age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

          secrets = {
            "services/forgejo/nvmeofKey" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/forgejo/nvmeofCtrlKey" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/forgejo/mailer/password" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            };
            "services/forgejo/users/kristian/password" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
              owner = config.services.forgejo.user;
            };
          };
        };

        networking.firewall.allowedTCPPorts = [ port ];

        users = {
          users.${config.services.forgejo.user} = {
            isSystemUser = true;
            name = config.services.forgejo.user;
            group = config.users.groups.${config.services.forgejo.group}.name;
            home = config.services.forgejo.stateDir;
            useDefaultShell = true;
          };

          groups.${config.services.forgejo.group} = {
            name = config.services.forgejo.group;
          };
        };

        services.postgresql.dataDir = "/var/lib/postgresql";

        systemd.tmpfiles.rules = [
          "d ${config.services.postgresql.dataDir} 0700 ${config.users.users.postgres.name} ${config.users.groups.postgres.name} - -"
        ];

        # NOTE: Both the postgresql dataDir rule above and the upstream forgejo module's rules live under the NVMe-oF-backed mounts,
        # so the normal early-boot tmpfiles pass applies them to the ephemeral root and they are gone once the mounts land.
        # They must be re-processed afterwards.
        systemd.services.forgejo-tmpfiles = {
          description = "Re-process tmpfiles rules for the forgejo and postgresql state directories";
          requires = [
            "var-lib-postgresql.mount"
            "var-lib-forgejo.mount"
          ];
          after = [
            "var-lib-postgresql.mount"
            "var-lib-forgejo.mount"
          ];
          requiredBy = [
            "postgresql.service"
            "forgejo-secrets.service"
          ];
          before = [
            "postgresql.service"
            "forgejo-secrets.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # Runs as root: the rules chown/chmod to postgres/git, which the services themselves cannot do from their own User= context.
            ExecStart = "${config.systemd.package}/bin/systemd-tmpfiles --create --prefix=${config.services.forgejo.stateDir} --prefix=${config.services.postgresql.dataDir}";
          };
        };

        # Using the following snippet, you can declaratively ensure these users will always exist:
        systemd.services.forgejo.preStart =
          let
            forgejoUserCommand = "${lib.getExe config.services.forgejo.package} admin user";
            username = "kristian";
            passwordPath = config.sops.secrets."services/forgejo/users/${username}/password".path;
          in
          ''
            ${forgejoUserCommand} create \
                --admin \
                --email 'git@krsnik.at' \
                --username '${username}' \
                --password "$(tr -d '\n' < '${passwordPath}')" \
                || true
          '';

        services.forgejo = {
          enable = true;

          package = pkgs.forgejo;

          user = "git";
          group = "git";

          database = {
            type = "postgres";
            createDatabase = true;
            user = config.services.forgejo.user;
            name = config.services.forgejo.user;
          };

          lfs.enable = true;

          settings = rec {
            server = {
              DOMAIN = "${subdomain}.${domain}";
              ROOT_URL = "https://${subdomain}.${domain}/";
              HTTP_PORT = port;
              START_SSH_SERVER = false;
              SSH_USER = config.services.forgejo.user;
              SSH_DOMAIN = domain;
              SSH_PORT = lib.head config.services.openssh.ports;
            };

            service = {
              # You can temporarily allow registration to create an admin user.
              DISABLE_REGISTRATION = true;
              REGISTER_EMAIL_CONFIRM = true;
              ENABLE_NOTIFY_MAIL = mailer.ENABLED;
            };

            # NOTE: You can send a test email from the web UI at:
            # Profile Picture > Site Administration > Configuration >  Mailer Configuration
            mailer = {
              ENABLED = true;
              SMTP_ADDR = "mail.krsnik.at";
              SMTP_PORT = 465;
              FROM = "forgejo@krsnik.at";
              USER = "forgejo@krsnik.at";
            };
          };

          secrets = {
            mailer.PASSWD = config.sops.secrets."services/forgejo/mailer/password".path;
          };
        };
      };

    nixosModules.service-forgejo-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      nvme-of = {
        enable = true;
        targets = {
          forgejo = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:forgejo";
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:cea8da8c-1ee5-46a1-8285-0c5f404746fe";
            dhchapSecretFile = config.sops.secrets."services/forgejo/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/forgejo/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/forgejo/nvmeofKey".sopsFileHash
              config.sops.secrets."services/forgejo/nvmeofCtrlKey".sopsFileHash
            ];

            mounts = {
              ${config.services.forgejo.stateDir} = {
                device = "/dev/disk/by-uuid/83b37bb1-6740-412e-86a3-091faf35a56f";
              };
              ${config.services.postgresql.dataDir} = {
                device = "${config.services.forgejo.stateDir}/postgresql";
                extraOptions = [ "bind" ];
              };
            };
          };
        };
      };
    };

    nixosModules.forgejo = {
      imports = [
        self.nixosModules.microvm-services
      ];

      # Give the 'keys' group read access to the decryption key
      systemd.tmpfiles.rules = [
        "f /run/secrets.d/age-keys.txt 0640 root keys"
      ];

      # Allow the microvm QEMU process to read the sops-nix age key
      systemd.services."microvm@forgejo".serviceConfig.SupplementaryGroups = [ "keys" ];

      microvm-services = {
        forgejo = {
          memorySize = 1024;
          mac = "02:00:00:00:00:05";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-forgejo
          ];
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
            proxyPass = "http://${self.inventory.forgejo.ip}:${toString port}";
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
