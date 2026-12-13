{ inputs, self, ... }:
let
  subdomain = "git";
  domain = "krsnik.at";
  port = 3000;
  public = true;
  # Clone URLs `forgejo@<sshDomain>:…`; the home connection forwards the SSH port to the VM.
  # The name within the zone `domain`, "@" for its apex.
  sshName = "@";
  sshDomain = if sshName == "@" then domain else "${sshName}.${domain}";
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
          self.nixosModules.monitored
          self.nixosModules.firewall-from
          inputs.sops-nix.nixosModules.default
          self.nixosModules.service-forgejo-filesystem
        ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/services/forgejo.sops.yaml";
          secrets = {
            # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
            "mailer/password" = { };
            "users/kristian/password" = {
              owner = config.services.forgejo.user;
            };
          };
        };

        # Only for homebase's reverse proxy (firewall-from).
        networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

        monitoring.scrape.forgejo.port = port;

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

        # Ensure the admin user exists.
        systemd.services.forgejo.preStart =
          let
            forgejoUserCommand = "${lib.getExe config.services.forgejo.package} admin user";
            username = "kristian";
            passwordPath = config.sops.secrets."users/${username}/password".path;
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
              SSH_DOMAIN = sshDomain;
              SSH_PORT = lib.head config.services.openssh.ports;
            };

            # Scraped directly by the monitoring server (monitoring.scrape below); the vhost hides it.
            metrics.ENABLED = true;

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
              SMTP_ADDR = (self.lib.configOf "vps").mailserver.fqdn;
              SMTP_PORT = 465;
              FROM = "forgejo@krsnik.at";
              USER = "forgejo@krsnik.at";
            };
          };

          secrets = {
            mailer.PASSWD = config.sops.secrets."mailer/password".path;
          };
        };
      };

    nixosModules.service-forgejo-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:cea8da8c-1ee5-46a1-8285-0c5f404746fe";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          forgejo = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:forgejo";

            mounts = {
              ${config.services.forgejo.stateDir} = {
                device = "/dev/disk/by-uuid/83b37bb1-6740-412e-86a3-091faf35a56f";
                # forgejo-secrets writes into the state directory before forgejo starts.
                services = [
                  "forgejo"
                  "forgejo-secrets"
                ];
              };
              ${config.services.postgresql.dataDir} = {
                device = "${config.services.forgejo.stateDir}/postgresql";
                extraOptions = [ "bind" ];
                services = [ "postgresql" ];
              };
            };
          };
        };
      };
    };

    # The service, on the host running its VM: the VM, homebase's reverse proxy entry and the SSH domain's
    # record. Removing this import removes all three.
    nixosModules.forgejo = { lib, ... }: {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.dns-zones
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services = {
        forgejo = {
          memorySize = 1024;
          modules = [
            self.nixosModules.service-forgejo
          ];
        };
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        inherit public;
        topologyService = "forgejo";

        locations."/" = {
          proxyPass = "http://${self.inventory.forgejo.ip}:${toString port}";
          recommendedProxySettings = true;
        };
        # Only for the monitoring server, which scrapes the VM directly.
        locations."= /metrics".return = "404";

        extraConfig = ''
          client_max_body_size 0M;
        '';
      };

      dns.zones = lib.mkIf public { ${domain}.${sshName}.A.values = [ { dynamic = true; } ]; };
    };
  };
}
