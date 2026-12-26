{ inputs, self, ... }:
let
  subdomain = "vpn";
  domain = "krsnik.at";
in
{
  flake = {
    nixosModules.vpn-server =
      { config, pkgs, ... }:
      let
        # Only the hosts' range: a /8 would also swallow foreign 10.x networks a client sits in (hotspots, hotels).
        lan = "10.0.0.0/24";
      in
      {
        imports = [
          inputs.sops-nix.nixosModules.sops
          self.nixosModules.monitored
          self.nixosModules.tailnet-client
          self.nixosModules.impermanent-root
        ];

        # headscale's database is the whole tailnet's node registry; tailscaled's node key, or it joins anew.
        impermanent-root.directories = [
          {
            directory = builtins.dirOf config.services.headscale.settings.database.sqlite.path;
            user = config.services.headscale.user;
            group = config.services.headscale.group;
            mode = "0750";
          }
          {
            directory = "/var/lib/tailscale";
            mode = "0700";
          }
        ];

        monitoring = {
          scrape.headscale.port = 9090;
          dashboards.headscale = {
            id = 24516;
            revision = 7;
            hash = "sha256-5/seRxEJb4DlfgPYceY1ie/Lgc454GMuQZcrwrFR8d0=";
          };
        };

        # The pre-auth key the trusted machines share (just new-tailnet-keys; expiry: docs/vpn.md).
        sops.secrets."tailnet/authKey".sopsFile = self.lib.rootPath "secrets/shared/tailnet.sops.yaml";

        services.tailscale = {
          enable = true;

          authKeyFile = config.sops.secrets."tailnet/authKey".path;

          port = 41641;

          # To enable subnet routing.
          useRoutingFeatures = "server";

          # The LAN behind homebase, for the tailnet (approved by the policy's autoApprovers below).
          extraSetFlags = [ "--advertise-routes=${lan}" ];
        };

        topology.self.interfaces.tailscale0.network = "vpn";

        networking.firewall.allowedUDPPorts = [ config.services.tailscale.port ];

        services.headscale = {
          enable = true;

          address = "127.0.0.1"; # only nginx talks to it
          port = 8080;

          settings = {
            server_url = "https://${subdomain}.${domain}";

            # Its own listener, apart from the API; only the monitoring server may reach it (monitoring.scrape).
            metrics_listen_addr = "0.0.0.0:9090";

            # Add our custom DNS with blocky.
            dns = {
              magic_dns = true;
              base_domain = "krsnik.internal";
              nameservers.global = [ self.inventory.homebase.ip ];
            };

            # Who may reach what. Without a policy every node reaches everything - the LAN included.
            # The vps faces the internet, so it joins with a tagged key (tag:vps) and may only answer, not open connections.
            # Rules for what it should reach go here; its backups are pulled from it instead (tag:backup).
            # The monitoring VM is in the tailnet only to reach the vps, tagged tag:monitoring; the backup VM likewise, tagged tag:backup.
            policy.path = pkgs.writeText "headscale-policy.json" (
              builtins.toJSON {
                tagOwners = {
                  "tag:vps" = [ "kristian@" ];
                  "tag:monitoring" = [ "kristian@" ];
                  "tag:backup" = [ "kristian@" ];
                };
                # homebase's LAN route needs no manual `headscale nodes approve-routes`.
                autoApprovers.routes.${lan} = [ "kristian@" ];
                acls = [
                  # kristian's devices (workstations, phone, homebase): everything, the LAN route included.
                  {
                    action = "accept";
                    src = [ "kristian@" ];
                    dst = [ "*:*" ];
                  }
                  # Prometheus scrapes the vps (its firewall opens the exporter ports to the monitoring VM alone).
                  {
                    action = "accept";
                    src = [ "tag:monitoring" ];
                    dst = [ "tag:vps:*" ];
                  }
                  # The backup VM pulls the vps' state over ssh (backup-source).
                  {
                    action = "accept";
                    src = [ "tag:backup" ];
                    dst = [ "tag:vps:22" ];
                  }
                  # The vps pushes its journal to Loki and its internet probes to Prometheus.
                  {
                    action = "accept";
                    src = [ "tag:vps" ];
                    dst = [
                      "tag:monitoring:3100"
                      "tag:monitoring:9090"
                    ];
                  }
                ];
              }
            );
          };
        };

        services.nginx.virtualHosts."${subdomain}.${domain}" = {
          public = true;
          # The public record even on the LAN: a lookup through the tailnet would give a LAN address that tailscaled, connecting outside the tunnel, can't reach from away.
          lanRecord = false;
          topologyService = "headscale";

          locations."/" = {
            proxyPass = "http://${config.services.headscale.address}:${toString config.services.headscale.port}";
            proxyWebsockets = true;
          };
        };

        environment.systemPackages = [ config.services.headscale.package ];
      };
  };
}
