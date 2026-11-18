{ inputs, self, ... }:
let
  subdomain = "anki";
  domain = "krsnik.at";
  port = 27701;
  public = true;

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

        defaultSopsFile = self.lib.rootPath "secrets/anki-sync-server.sops.yaml";
        secrets = {
          # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          "users/kristian/password" = {
            owner = config.users.users.anki-sync.name;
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
            passwordFile = config.sops.secrets."users/${username}/password".path;
          }
        ];
      };
    };

    nixosModules.service-anki-sync-server-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:40d8e51a-a8b1-43ae-82db-164599a61877";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          anki-sync-server = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:anki-sync-server";

            mounts.${config.services.anki-sync-server.baseDirectory} = {
              device = "/dev/disk/by-uuid/44b64997-1ddc-41a7-addd-dde89f0b85a1";
              services = [ "anki-sync-server" ];
            };
          };
        };
      };
    };

    nixosModules.anki-sync-server = {
      imports = [ self.nixosModules.microvm-services ];

      microvm-services = {
        anki-sync-server = {
          mac = "02:00:00:00:00:01";
          nicLink = "ens2";
          modules = [
            self.nixosModules.remote-deploy
            self.nixosModules.topology
            self.nixosModules.service-anki-sync-server
          ];
        };
      };
    };

    nixosModules."${subdomain}.${domain}" = {
      services.nginx = {
        enable = true;

        virtualHosts."${subdomain}.${domain}" = {
          inherit public;

          locations."/" = {
            proxyPass = "http://${self.inventory.anki-sync-server.ip}:${toString port}";
            recommendedProxySettings = true;
          };
        };
      };
    };
  };
}
