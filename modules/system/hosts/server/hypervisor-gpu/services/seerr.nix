{ inputs, self, ... }:
let
  subdomain = "requests";
  domain = "krsnik.at";
  port = 5055;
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
    nixosModules.seerr = { config, lib, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.hypervisor-gpu-hardware-configuration
        self.nixosModules.seerr-filesystem
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
      };

      users = {
        users.seerr = {
          isSystemUser = true;
          group = config.users.groups.seerr.name;
        };
        groups.seerr = { };
      };

      # The state dir is an NVMe-oF mount. DynamicUser would try to move it into /var/lib/private (EBUSY on a mountpoint).
      systemd.services.seerr.serviceConfig = {
        DynamicUser = lib.mkForce false;
        User = config.users.users.seerr.name;
        Group = config.users.users.seerr.group;
      };

      services.seerr = {
        enable = true;

        inherit port;

        openFirewall = true;

        # Pinned so the stateVersion-dependent default (/var/lib/jellyseerr/config before 26.05) can't move it off the mount.
        configDir = "/var/lib/seerr";
      };
    };

    nixosModules.seerr-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      nvme-of = {
        enable = true;
        targets = {
          seerr = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:seerr";

            mounts.${config.services.seerr.configDir} = {
              device = "/dev/disk/by-uuid/513964af-9d61-45d9-82c6-49c5b89c0770";
              services = [ "seerr" ];
              # The hypervisor is not dedicated to seerr - it runs every other
              # microvm too, so a missing volume must not hold up its boot.
              nofail = true;
            };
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
            proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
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
