{ self, ... }: {
  flake = {
    nixosModules.passbolt = self.lib.sandbox "passbolt" (
      { guest, ... }: {
        topology.name = "Passbolt";

        vm = {
          memorySize = 1024;
          volumes.tmp-var = {
            mountPoint = "/var";
            size = 5 * 1024;
          };
        };

        expose.pass = {
          port = 30080;
          public = true;
          vhost.extraConfig = ''
            client_max_body_size 0M;
          '';
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:32b3bfef-8f26-45c8-8144-00f94e2ab566";
        persist.volume = {
          uuid = "6d557030-ef4e-4747-9de6-39fff4d6e055";
          mountPoint = "/mnt/services/passbolt";
          services = with guest.virtualisation.oci-containers.containers; [
            passbolt-db.serviceName
            passbolt.serviceName
          ];
        };

        # Podman's images; the home holds nothing else.
        persist.cache = {
          directory = guest.users.users.passbolt.home;
          user = guest.users.users.passbolt.name;
        };

        secrets.entries = {
          "db/password".random = true;
          "email/password" = { };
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
            web = sandbox.expose.pass;
            dataDir = sandbox.persist.volume.mountPoint;
          in
          {
            sops = {
              templates = {
                passbolt-db = {
                  content = ''
                    MYSQL_PASSWORD=${config.sops.placeholder."db/password"}
                  '';
                  owner = config.users.users.passbolt.name;
                };

                passbolt = {
                  content = ''
                    # Database configuration
                    DATASOURCES_DEFAULT_PASSWORD=${config.sops.placeholder."db/password"}

                    # Email configuration
                    EMAIL_TRANSPORT_DEFAULT_PASSWORD=${config.sops.placeholder."email/password"}
                  '';
                  owner = config.users.users.passbolt.name;
                };
              };
            };

            users = {
              users.passbolt = {
                isSystemUser = true;
                # Fixed, so rootless podman's RequiresMountsFor=/run/user/<uid>/containers gets a uid; the value it had.
                uid = 997;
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

              groups.passbolt.gid = 996;
            };

            systemd.services = {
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

                  inherit (self.lib.dockerImage pkgs "mariadb:10.11") image imageFile;

                  autoStart = true;

                  networks = [ "passbolt-net" ];

                  environmentFiles = [ config.sops.templates.passbolt-db.path ];

                  environment = {
                    MYSQL_RANDOM_ROOT_PASSWORD = "true";
                    MYSQL_DATABASE = "passbolt";
                    MYSQL_USER = "passbolt";
                  };

                  volumes = [ "${dataDir}/db:/var/lib/mysql:U" ];
                };

                passbolt = {
                  podman.user = config.users.users.passbolt.name;

                  inherit (self.lib.dockerImage pkgs "passbolt/passbolt:latest-ce-non-root") image imageFile;

                  autoStart = true;

                  networks = [ "passbolt-net" ];

                  dependsOn = [ "passbolt-db" ];

                  ports = [ "${toString web.port}:8080/tcp" ];

                  environment = rec {
                    APP_FULL_BASE_URL = "${if web.public then "https" else "http"}://${web.fqdn}";

                    # Database configuration
                    DATASOURCES_DEFAULT_HOST = "passbolt-db";
                    DATASOURCES_DEFAULT_USERNAME = "passbolt";
                    DATASOURCES_DEFAULT_DATABASE = "passbolt";

                    # Email configuration
                    EMAIL_TRANSPORT_DEFAULT_HOST = "ssl://${(self.lib.configOf "mail").mailserver.fqdn}";
                    EMAIL_TRANSPORT_DEFAULT_PORT = "465";
                    EMAIL_TRANSPORT_DEFAULT_USERNAME = "passbolt@krsnik.at";
                    EMAIL_DEFAULT_FROM_NAME = "krsnik.at Password Service";
                    EMAIL_DEFAULT_FROM = EMAIL_TRANSPORT_DEFAULT_USERNAME;

                    # Passbolt Settings
                    PASSBOLT_EMAIL_VALIDATE_MX = "true";
                  };

                  environmentFiles = [ config.sops.templates.passbolt.path ];

                  cmd = [
                    "/usr/bin/wait-for.sh"
                    "-t"
                    "0"
                    "passbolt-db:3306"
                    "--"
                    "/docker-entrypoint.sh"
                  ];

                  volumes = [
                    "${dataDir}/gpg:/etc/passbolt/gpg:U"
                    "${dataDir}/jwt:/etc/passbolt/jwt:U"
                  ];
                };
              };
            };
          };
      }
    );
  };
}
