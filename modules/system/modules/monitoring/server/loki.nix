{ self, ... }: {
  flake = {
    # Stores the journals the agents push (monitoring.logs) and evaluates their log alert rules (monitoring.logRules),
    # which go to the same Alertmanager as the metric alerts.
    nixosModules.monitoring-loki =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server;
        loki = config.services.loki;
        port = 3100;

        # Without authentication every push lands in the tenant "fake", and the ruler reads its rules from that
        # tenant's directory.
        rules = pkgs.writeTextDir "fake/rules.json" (
          builtins.toJSON { groups = self.lib.monitoring.ruleGroups (m: m.logRules) cfg.machines; }
        );
      in
      {
        key = "monitoring-loki";

        imports = [ self.nixosModules.monitored ];

        services.loki = {
          enable = true;
          configuration = {
            auth_enabled = false;
            analytics.reporting_enabled = false;

            server = {
              http_listen_port = port;
              grpc_listen_address = "127.0.0.1";
            };
            # Its parts talk over gRPC, which only listens locally.
            frontend.address = "127.0.0.1";

            # A single process, everything on the local disk.
            common = {
              path_prefix = loki.dataDir;
              replication_factor = 1;
              ring = {
                instance_addr = "127.0.0.1";
                kvstore.store = "inmemory";
              };
              storage.filesystem = {
                chunks_directory = "${loki.dataDir}/chunks";
                rules_directory = "${loki.dataDir}/rules";
              };
            };

            schema_config.configs = [
              {
                from = "2026-12-01";
                store = "tsdb";
                object_store = "filesystem";
                schema = "v13";
                index = {
                  prefix = "index_";
                  period = "24h";
                };
              }
            ];

            limits_config.retention_period = cfg.retention.logs;

            # Applies the retention.
            compactor = {
              working_directory = "${loki.dataDir}/compactor";
              retention_enabled = true;
              delete_request_store = "filesystem";
            };

            ruler = {
              storage = {
                type = "local";
                local.directory = "${rules}";
              };
              rule_path = "${loki.dataDir}/ruler";
              alertmanager_url = "http://127.0.0.1:${toString config.services.prometheus.alertmanager.port}";
            };
          };
        };

        # Pushes only from the machines that ship their journal; Prometheus (this machine) reads it over loopback.
        networking.firewall.allowedTCPPortsFrom =
          lib.genAttrs (self.lib.monitoring.logSources cfg.machines)
            (_: [
              port
            ]);

        monitoring.scrape.loki.port = port;
      };
  };
}
