{ self, ... }:
{
  flake = {
    nixosModules.forgejo = self.lib.sandbox "forgejo" (
      { guest, ... }: {
        vm = {
          memorySize = 1536;
          cpuWeight = 400;
        };

        expose.git = {
          port = 3000;
          public = true;
          vhost.extraConfig = ''
            client_max_body_size 0M;
          '';
        };

        # Clone URLs `forgejo@<ssh fqdn>:…`: the router forwards the SSH port to the VM.
        forwarded.ssh = {
          name = "@";
          port = builtins.head guest.services.openssh.ports;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:cea8da8c-1ee5-46a1-8285-0c5f404746fe";
        persist.volume = {
          uuid = "83b37bb1-6740-412e-86a3-091faf35a56f";
          mountPoint = guest.services.forgejo.stateDir;
          # forgejo-secrets writes into the state directory before forgejo starts.
          services = [
            "forgejo"
            "forgejo-secrets"
          ];
          postgresql = true;
        };

        secrets.entries = {
          "mailer/password" = { };
          "users/kristian/password".owner = guest.services.forgejo.user;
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
            web = sandbox.expose.git;
            ssh = sandbox.forwarded.ssh;
          in
          {
            # On the web port: the vhost hides it while the monitoring server runs (sandboxes).
            monitoring.scrape = lib.mkIf config.monitoring.serverEnabled { forgejo.port = web.port; };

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
                  DOMAIN = web.fqdn;
                  ROOT_URL = "https://${web.fqdn}/";
                  HTTP_PORT = web.port;
                  START_SSH_SERVER = false;
                  SSH_USER = config.services.forgejo.user;
                  SSH_DOMAIN = ssh.fqdn;
                  SSH_PORT = ssh.port;
                };

                # Only for the monitoring server, which scrapes it directly (monitoring.scrape above).
                metrics.ENABLED = config.monitoring.serverEnabled;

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
                  SMTP_ADDR = (self.lib.configOf "mail").mailserver.fqdn;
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
      }
    );
  };
}
