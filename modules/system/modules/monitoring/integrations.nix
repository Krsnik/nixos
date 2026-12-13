{ self, ... }: {
  flake = {
    # Exporters for common daemons, wherever they run: a machine with PostgreSQL, Redis or nginx gets the matching
    # exporter and the alerts about it, without its service module asking. Part of the agent.
    nixosModules.monitoring-integrations =
      { config, lib, ... }:
      let
        exporters = config.services.prometheus.exporters;

        redisServers = lib.filterAttrs (_: server: server.enable) config.services.redis.servers;

        # A plain stub_status endpoint on loopback. Not nginx's statusPage: that adds a `localhost` vhost, which the
        # reverse proxy would refuse (no domain) and give https.
        nginxStatusPort = 8079;
      in
      {
        key = "monitoring-integrations";

        imports = [ self.nixosModules.monitored ];

        config = lib.mkMerge [
          (lib.mkIf config.services.postgresql.enable {
            services.prometheus.exporters.postgres = {
              enable = true;
              # Peer authentication over the local socket: no password to keep.
              runAsLocalSuperUser = true;
            };
            monitoring = {
              scrape.postgres.port = exporters.postgres.port;
              dashboards.postgres = {
                id = 9628;
                revision = 8;
                hash = "sha256-UhusNAZbyt7fJV/DhFUK4FKOmnTpG0R15YO2r+nDnMc=";
              };
              rules.postgres = [
                {
                  alert = "PostgresDown";
                  expr = "pg_up == 0";
                  for = "5m";
                  labels.severity = "critical";
                  annotations.summary = "{{ $labels.instance }}: PostgreSQL doesn't answer";
                }
              ];
            };
          })

          # One exporter per machine, for its one server (only dawarich has one today).
          (lib.mkIf (redisServers != { }) (
            let
              server = lib.head (lib.attrValues redisServers);
            in
            {
              assertions = [
                {
                  assertion = lib.length (lib.attrNames redisServers) == 1;
                  message = "monitoring-integrations: the redis exporter watches one server, but ${config.networking.hostName} runs several.";
                }
              ];
              services.prometheus.exporters.redis = {
                enable = true;
                extraFlags = [
                  (
                    if server.unixSocket != null then
                      "-redis.addr=unix://${server.unixSocket}"
                    else
                      "-redis.addr=redis://${server.bind}:${toString server.port}"
                  )
                ];
              };
              systemd.services.prometheus-redis-exporter.serviceConfig = {
                # The socket is the server's group's (unixSocketPerm 660).
                SupplementaryGroups = [ server.group ];
                RestrictAddressFamilies = [
                  "AF_INET"
                  "AF_INET6"
                ];
              };
              monitoring = {
                scrape.redis.port = exporters.redis.port;
                dashboards.redis = {
                  id = 11835;
                  revision = 1;
                  hash = "sha256-vWcmT9DXP2M6Z7O4+dTl8uUnxWng6Ubo9REWiSKxi5Y=";
                };
                rules.redis = [
                  {
                    alert = "RedisDown";
                    expr = "redis_up == 0";
                    for = "5m";
                    labels.severity = "critical";
                    annotations.summary = "{{ $labels.instance }}: Redis doesn't answer";
                  }
                ];
              };
            }
          ))

          (lib.mkIf config.services.nginx.enable {
            services.nginx.appendHttpConfig = ''
              server {
                listen 127.0.0.1:${toString nginxStatusPort};
                location = /stub_status {
                  stub_status;
                }
              }
            '';
            services.prometheus.exporters.nginx = {
              enable = true;
              scrapeUri = "http://127.0.0.1:${toString nginxStatusPort}/stub_status";
            };
            monitoring = {
              scrape.nginx.port = exporters.nginx.port;
              dashboards.nginx = {
                id = 12708;
                revision = 1;
                hash = "sha256-T1HqWbwt+i/We+Y2B7hcl3CijGxZF5QI38aPcXjk9y0=";
              };
            };
          })
        ];
      };
  };
}
