{ inputs, self, ... }:
let
  domain = "krsnik.at";

  webSubdomain = "notes";
  webPort = 8080;

  syncSubdomain = "sync.${webSubdomain}";
  syncPort = 8081;

  publishSubdomain = "blog";
  publishPort = 8082;

  dataRoot = "/var/lib/logseq";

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
    nixosModules.service-logseq =
      { config, ... }:
      let
        oidc = rec {
          oidcIssuer = "https://auth.krsnik.at/realms/logseq";
          oidcClientId = "logseq";
          oidcJwksUrl = "${oidcIssuer}/protocol/openid-connect/certs";
        };
      in
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          inputs.logseq.nixosModules.logseq-webapp
          inputs.logseq.nixosModules.logseq-sync-worker
          inputs.logseq.nixosModules.logseq-publish
          self.nixosModules.service-logseq-filesystem
        ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/logseq.sops.yaml";
          secrets = {
            # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          };
        };

        users = {
          users.logseq = {
            isSystemUser = true;
            description = "Logseq user";
            group = config.users.groups.logseq.name;
          };

          groups.logseq = { };
        };

        services.logseq-webapp = {
          enable = true;

          port = webPort;
          openFirewall = true;
          clientConfig = {
            inherit (oidc) oidcIssuer;

            cognitoClientId = oidc.oidcClientId;
            # The web app's own nginx answers POST /file-sync/user_info.
            apiDomain = "${webSubdomain}.${domain}";
            syncUrl = "https://${syncSubdomain}.${domain}";
            publishUrl = "https://${publishSubdomain}.${domain}";
          };
        };

        services.logseq-sync-worker = {
          enable = true;

          inherit (oidc) oidcIssuer oidcClientId oidcJwksUrl;

          port = syncPort;
          openFirewall = true;
          user = config.users.users.logseq.name;
          dataDir = "${dataRoot}/sync-worker";
          # MCP clients check the OAuth metadata against the URL they use.
          publicUrl = "https://${syncSubdomain}.${domain}";
        };

        services.logseq-publish = {
          enable = true;

          inherit (oidc) oidcIssuer oidcClientId oidcJwksUrl;

          port = publishPort;
          openFirewall = true;
          user = config.users.users.logseq.name;
          dataDir = "${dataRoot}/publish-worker";
        };
      };

    nixosModules.service-logseq-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:42bf9084-4ef0-4b2a-a48b-86d811451b27";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          logseq = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:logseq";

            mounts."${dataRoot}" = {
              device = "/dev/disk/by-uuid/8d02e252-16eb-4925-a184-7ae45f052fe4";
              services = [
                "logseq-sync-worker"
                "logseq-publish"
              ];
            };
          };
        };
      };
    };

    nixosModules.logseq = {
      imports = [
        self.nixosModules.microvm-services
      ];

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

          locations."/" = {
            proxyPass = "http://${self.inventory.logseq.ip}:${toString syncPort}";
            recommendedProxySettings = true;
            proxyWebsockets = true;
            # The sync websocket can sit idle for long (no client-side ping);
            # nginx would drop it after the default 60s.
            extraConfig = ''
              proxy_read_timeout 3600s;
            '';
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
