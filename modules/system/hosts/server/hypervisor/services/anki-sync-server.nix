{ inputs, self, ... }:
let
  subdomain = "anki";
  domain = "krsnik.at";
  port = 27701;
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
    nixosModules.service-anki-sync-server = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.service-anki-sync-server-filesystem
      ];

      sops = {
        useSystemdActivation = true;
        age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

        secrets = {
          "services/anki-sync-server/kristian" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
            owner = config.users.users.anki-sync.name;
          };
          "services/anki-sync-server/nvmeofKey" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
          "services/anki-sync-server/nvmeofCtrlKey" = {
            sopsFile = "${self}/secrets/hypervisor.sops.yaml";
          };
        };
      };

      users = {
        users.anki-sync = {
          isSystemUser = true;
          description = "Anki Sync Server user";
          group = config.users.groups.anki-sync.name;
        };

        groups.anki-sync = { };
      };

      systemd.services.anki-sync-dir = {
        description = "Ensure Anki Sync Server data directory exists and is owned by the correct user";
        wantedBy = [ "multi-user.target" ];
        serviceConfig.Type = "oneshot";
        script = ''
          mkdir -p '${config.services.anki-sync-server.baseDirectory}'
          chown -R '${config.users.users.anki-sync.name}' '${config.services.anki-sync-server.baseDirectory}'
        '';
      };

      # override the unit to run as that user and point base directory to the external path
      systemd.services.anki-sync-server.serviceConfig = {
        DynamicUser = lib.mkForce false;
        User = config.users.users.anki-sync.name;
      };

      services.anki-sync-server = {
        enable = true;

        inherit port;

        address = "::";
        openFirewall = true;

        baseDirectory = "/var/lib/anki-sync-server";

        users = [
          rec {
            username = "kristian";
            passwordFile = config.sops.secrets."services/anki-sync-server/users/${username}/password".path;
          }
        ];
      };
    };

    nixosModules.service-anki-sync-server-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        ${config.services.anki-sync-server.baseDirectory} = {
          device = "/dev/disk/by-uuid/44b64997-1ddc-41a7-addd-dde89f0b85a1";
          fsType = "ext4";
          options = [
            "nofail"
            "x-systemd.requires=${config.nvme-of.targets.anki-sync-server.serviceName}.service"
            "x-systemd.after=${config.nvme-of.targets.anki-sync-server.serviceName}.service"
          ];
        };
      };

      nvme-of = {
        enable = true;
        targets = {
          anki-sync-server = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:anki-sync-server";
            hostNqn = "nqn.2014-08.org.nvmexpress:uuid:40d8e51a-a8b1-43ae-82db-164599a61877";
            dhchapSecretFile = config.sops.secrets."services/anki-sync-server/nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."services/anki-sync-server/nvmeofCtrlKey".path;
            restartTriggers = [
              config.sops.secrets."services/anki-sync-server/nvmeofKey".sopsFileHash
              config.sops.secrets."services/anki-sync-server/nvmeofCtrlKey".sopsFileHash
            ];
          };
        };
      };
    };

    nixosModules.anki-sync-server = { config, ... }: {
      imports = [
        self.nixosModules.microvm-services
      ];

      # Give the 'keys' group read access to the decryption key
      systemd.tmpfiles.rules = [
        "f /run/secrets.d/age-keys.txt 0640 root keys"
      ];

      # Allow the microvm QEMU process to read the sops-nix age key
      systemd.services."microvm@anki-sync-server".serviceConfig.SupplementaryGroups = [ "keys" ];

      microvm-services = {
        anki-sync-server = {
          mac = "02:00:00:00:00:01";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-anki-sync-server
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
            proxyPass = "http://${self.inventory.anki-sync-server.ip}:${toString port}";
            recommendedProxySettings = true;
          };

          extraConfig = ''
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
