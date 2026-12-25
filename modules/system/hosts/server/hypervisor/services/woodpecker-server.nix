{ self, ... }: {
  flake = {
    nixosModules.woodpecker-server = self.lib.sandbox "woodpecker-server" ({
      topology.name = "Woodpecker";

      vm.memorySize = 1024;

      expose.ci = {
        port = 8000;
        public = true;
        vhost.extraConfig = ''
          client_max_body_size 0M;
        '';
      };

      persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:58fb58c6-7177-4f5f-b37f-5d6b79d55daa";
      persist.volume = {
        uuid = "e3d2a097-4733-40c6-8fe2-c651e84f86fe";
        mountPoint = "/var/lib/woodpecker-server";
        services = [ "woodpecker-server" ];
      };

      secrets.entries.forgejo-secret = { };

      nixos =
        {
          config,
          lib,
          sandbox,
          ...
        }:
        let
          web = sandbox.expose.ci;
          grpc_port = 9000;
          metricsPort = 9001;
        in
        {

          sops = {
            templates.woodpecker-server = {
              content = ''
                WOODPECKER_FORGEJO_SECRET=${config.sops.placeholder.forgejo-secret}
              '';
            };
          };

          # The agents' gRPC only for the agents' VM (firewall-from); the UI only for homebase's reverse proxy (sandboxes).
          networking.firewall.allowedTCPPortsFrom.${self.inventory.woodpecker-agents.ip} = [ grpc_port ];

          users = {
            users.woodpecker = {
              isSystemUser = true;
              group = config.users.groups.woodpecker.name;
            };

            groups.woodpecker = { };
          };

          # DynamicUser's allocated UID doesn't survive a reboot on this impermanent root, so ownership of the
          # NVMe-oF-backed state dir would drift every boot. Run as a fixed user instead; systemd's StateDirectory=
          # handling re-chowns it to that fixed user on every start, and implicitly orders the service after the mount.
          systemd.services.woodpecker-server.serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = config.users.users.woodpecker.name;
            Group = config.users.groups.woodpecker.name;
          };

          services.woodpecker-server = {
            enable = true;

            environment = {
              WOODPECKER_OPEN = "true";
              WOODPECKER_ADMIN = "kristian";

              WOODPECKER_HOST = "https://${web.fqdn}";
              SERVER_ADDR = ":${toString web.port}";
              GRPC_ADDR = ":${toString grpc_port}";
              # /metrics on the UI port wants a bearer token; this port serves it without one, and the firewall opens it to the monitoring server only (monitoring.scrape).
              WOODPECKER_METRICS_SERVER_ADDR = ":${toString metricsPort}";

              WOODPECKER_FORGEJO = "true";
              WOODPECKER_FORGEJO_URL = lib.removeSuffix "/" (self.lib.configOf "forgejo")
              .services.forgejo.settings.server.ROOT_URL;
              WOODPECKER_FORGEJO_CLIENT = "79e01a33-1e03-47ab-abc7-4863a547e8c8";
            };

            environmentFile = [ config.sops.templates.woodpecker-server.path ];
          };

          monitoring = {
            scrape.woodpecker.port = metricsPort;

            # grafana.com has none. The pipeline metrics live in the server's memory, so they start over when it restarts.
            builtDashboards.woodpecker =
              let
                inherit (self.lib.grafana) dashboard timeseries;
                at = x: y: w: h: {
                  inherit
                    x
                    y
                    w
                    h
                    ;
                };
              in
              dashboard {
                uid = "woodpecker";
                title = "Woodpecker";
                panels = [
                  (timeseries "Steps" (at 0 0 12 8) "short" [
                    {
                      expr = "woodpecker_running_steps";
                      legend = "running";
                    }
                    {
                      expr = "woodpecker_pending_steps";
                      legend = "pending (no free agent)";
                    }
                    {
                      expr = "woodpecker_waiting_steps";
                      legend = "waiting on other steps";
                    }
                  ])
                  (timeseries "Agents connected" (at 12 0 12 8) "short" [
                    {
                      expr = "woodpecker_worker_count";
                      legend = "agents";
                    }
                  ])
                  (timeseries "Pipelines finished per hour" (at 0 8 12 8) "short" [
                    {
                      expr = ''sum by (status) (increase(woodpecker_pipeline_count{pipeline="total"}[1h]))'';
                      legend = "{{status}}";
                    }
                  ])
                  (timeseries "Last pipeline's duration" (at 12 8 12 8) "s" [
                    {
                      expr = ''woodpecker_pipeline_time{pipeline="total"}'';
                      legend = "{{repo}} {{branch}} ({{status}})";
                    }
                  ])
                ];
              };
          };
        };
    });
  };
}
