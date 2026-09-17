{ inputs, self, ... }:
let
  subdomain = "auth";
  domain = "krsnik.at";
  port = 80;
  public = false;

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
    nixosModules.service-keycloak = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
      ];

      sops = {
        useSystemdActivation = true;
        age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

        secrets = {
          "services/keycloak/realms/logseq/users/kristian/password" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
          "services/keycloak/database/password" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
        };

        templates."keycloak/realms/logseq" = {
          content = builtins.toJSON {
            realm = "logseq";
            enabled = true;
            clients = [
              {
                clientId = "logseq";
                enabled = true;

                protocol = "openid-connect";
                publicClient = true;
                standardFlowEnabled = true;

                redirectUris = [
                  "https://notes.krsnik.at/*" # TODO: actual callback address
                ];

                webOrigins = [
                  "https://notes.krsnik.at"
                ];
              }
            ];
            users = [
              {
                enabled = true;
                firstName = "Kristian";
                lastName = "Krsnik";
                username = "kristian";
                email = "kristian@krsnik.at";
                credentials = [
                  {
                    type = "password";
                    temporary = false;
                    value = config.sops.placeholder."services/keycloak/realms/logseq/users/kristian/password";
                  }
                ];
              }
            ];
          };
          owner = config.systemd.services.keycloak.serviceConfig.User;
        };
      };

      networking.firewall.allowedTCPPorts = [ port ];

      users = {
        users.keycloak = {
          isSystemUser = true;
          description = "Keycloak user";
          group = config.users.groups.keycloak.name;
        };

        groups.keycloak = { };
      };

      services.postgresql.enable = true;

      services.keycloak = {
        enable = true;

        database = {
          type = "postgresql";
          createLocally = true;
          passwordFile = config.sops.secrets."services/keycloak/database/password".path;
        };

        settings = {
          hostname = "${subdomain}.${domain}";

          http-enabled = true;
          http-port = port;

          proxy-headers = "xforwarded";
        };

        realmFiles = [
          config.sops.templates."keycloak/realms/logseq".path
        ];
      };
    };

    nixosModules.keycloak = {
      imports = [
        self.nixosModules.microvm-services
      ];

      # Give the 'keys' group read access to the decryption key
      systemd.tmpfiles.rules = [
        "f /run/secrets.d/age-keys.txt 0640 root keys"
      ];

      # Allow the microvm QEMU process to read the sops-nix age key
      systemd.services."microvm@keycloak".serviceConfig.SupplementaryGroups = [ "keys" ];

      microvm-services = {
        keycloak = {
          memorySize = 2560;
          mac = "02:00:00:00:00:04";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-keycloak
          ];
          volumes = {
            tmp-var = {
              mountPoint = "/var";
              size = 2 * 1024;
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
            proxyPass = "http://${self.inventory.keycloak.ip}:${toString port}";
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
