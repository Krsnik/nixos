{ inputs, self, ... }:
let
  subdomain = "tv";
  domain = "krsnik.at";
  port = 8409;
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
    nixosModules.ersatztv =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          self.nixosModules.hypervisor-gpu-hardware-configuration
          self.nixosModules.ersatztv-filesystem
        ];

        nixpkgs.overlays = [ self.overlays.unstable ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
        };

        # The state dir is an NVMe-oF mount. DynamicUser would try to move it into /var/lib/private (EBUSY on a mountpoint),
        # so use the module's static user instead. StateDirectory= then chowns the mounted dir to it recursively on every start.
        systemd.services.ersatztv.serviceConfig.DynamicUser = lib.mkForce false;

        services.ersatztv = {
          enable = true;

          package = pkgs.unstable.ersatztv;

          openFirewall = true;

          environment = {
            ETV_UI_PORT = port;
            ETV_STREAMING_PORT = port + 1;
          };
        };
      };

    nixosModules.ersatztv-filesystem = { config, ... }: {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      nvme-of = {
        enable = true;
        targets = {
          ersatztv = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:ersatztv";

            mounts."/var/lib/ersatztv" = {
              device = "/dev/disk/by-uuid/a1f25d41-4782-42c2-bd4c-ffc0337e4c6a";
              services = [ "ersatztv" ];
              # The hypervisor is not dedicated to ersatztv - it runs every other
              # microvm too, so a missing media volume must not hold up its boot.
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

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.homebase.ip;
    };
  };
}
