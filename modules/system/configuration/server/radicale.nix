{ inputs, self, ... }:
let
  subdomain = "cal";
  domain = "krsnik.at";
in
{
  flake = {
    nixosModules.radicale = { config, ... }: {
      imports = [
        self.nixosModules.vps-radicale-secrets
        self.nixosModules.dns-zones
        self.nixosModules.backup-source
        self.nixosModules.impermanent-root
      ];

      # Calendars and address books. Fixed IDs: the backup keeps owners as numbers.
      backup-source.paths.radicale = "/var/lib/radicale";
      impermanent-root.directories = [ "/var/lib/radicale" ];
      users.users.radicale.uid = self.inventory.ids.radicale.uid;
      users.groups.radicale.gid = self.inventory.ids.radicale.gid;

      # Public, served from this host (its certificate is issued over HTTP-01).
      dns.zones.${domain}.${subdomain}.A.values = [ self.inventory.${config.networking.hostName}.ip ];

      topology.self.services.radicale.info = "https://${subdomain}.${domain}";

      services = {
        radicale = {
          enable = true;

          settings = {
            auth = {
              type = "htpasswd";
              htpasswd_filename = config.sops.templates.radicale-users.path;
              htpasswd_encryption = "bcrypt";
            };
          };
        };

        nginx = {
          enable = true;

          virtualHosts = {
            "${subdomain}.${domain}" = {
              forceSSL = true;
              enableACME = true;

              locations."/" = {
                proxyPass = "http://localhost:5232/";
                extraConfig = ''
                  proxy_set_header  X-Script-Name "";
                  proxy_set_header  X-Forwarded-For $proxy_add_x_forwarded_for;
                  proxy_pass_header Authorization;
                '';
              };
            };
          };
        };
      };

      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${subdomain}.${domain}".listen;
    };

    nixosModules.vps-radicale-secrets = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;

        secrets."radicale/gabriele@krsnik.at/hashedPassword" = {
          sopsFile = self.lib.rootPath "secrets/hosts/vps.sops.yaml";
        };

        templates.radicale-users = {
          content = lib.concatStringsSep "\n" (
            (lib.mapAttrsToList (
              mail: user: "${mail}:${config.sops.placeholder."mailserver/${mail}/hashedPassword"}"
            ) config.mailserver.accounts)
            ++ [
              "gabriele@krsnik.at:${config.sops.placeholder."radicale/gabriele@krsnik.at/hashedPassword"}"
            ]
          );
          owner = config.services.radicale.user;
        };
      };
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.vps.ip;
    };
  };
}
