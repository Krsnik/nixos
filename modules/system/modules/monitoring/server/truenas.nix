{ self, ... }: {
  flake = {
    # What TrueNAS' Graphite stream (monitoring-graphite) leaves out, from its API: pool health and capacity, scrubs,
    # disk temperatures and TrueNAS' own alerts (which include SMART failures). The key belongs to a read-only user.
    nixosModules.monitoring-truenas =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server.truenas;
        port = 9814;

        exporter =
          pkgs.writers.writePython3 "truenas-exporter"
            {
              libraries = with pkgs.python3Packages; [
                prometheus-client
                websockets
              ];
              flakeIgnore = [ "E501" ];
            }
            (
              builtins.readFile (self.lib.rootPath "modules/system/modules/monitoring/server/truenas-exporter.py")
            );

        inherit (self.lib.grafana)
          dashboard
          timeseries
          panel
          prometheus
          ;
        at = x: y: w: h: {
          inherit
            x
            y
            w
            h
            ;
        };

        storage = dashboard {
          uid = "nas-storage";
          title = "NAS storage";
          from = "now-30d";
          # As often as the exporter polls.
          refresh = "5m";
          panels = [
            (panel {
              type = "stat";
              title = "Pools";
              gridPos = at 0 0 8 6;
              targets = [
                {
                  expr = "truenas_pool_healthy";
                  legend = "{{pool}}";
                }
              ];
              options = {
                reduceOptions.calcs = [ "lastNotNull" ];
                textMode = "value_and_name";
                colorMode = "background";
              };
              fieldConfig.mappings = [
                {
                  type = "value";
                  options = {
                    "0" = {
                      text = "unhealthy";
                      color = "red";
                    };
                    "1" = {
                      text = "healthy";
                      color = "green";
                    };
                  };
                }
              ];
            })
            (timeseries "Pool usage (raw, as TrueNAS' capacity alerts count it)" (at 8 0 16 6) "percentunit" [
              {
                expr = "truenas_pool_allocated_bytes / truenas_pool_size_bytes";
                legend = "{{pool}}";
              }
            ])
            (timeseries "Still storable (after parity)" (at 0 6 12 8) "bytes" [
              {
                expr = "truenas_pool_available_bytes";
                legend = "{{pool}}";
              }
            ])
            (timeseries "Stored (after parity)" (at 12 6 12 8) "bytes" [
              {
                expr = "truenas_pool_used_bytes";
                legend = "{{pool}}";
              }
            ])
            (timeseries "Disk temperatures" (at 0 14 16 9) "celsius" [
              {
                expr = "truenas_disk_temperature_celsius";
                legend = "{{disk}} ({{model}})";
              }
            ])
            (timeseries "Days since the last scrub" (at 16 14 8 9) "d" [
              {
                expr = "(time() - truenas_pool_scrub_end_timestamp_seconds) / 86400";
                legend = "{{pool}}";
              }
            ])
            # The current alerts as rows (an instant query in table format), not as series over time.
            (
              panel {
                type = "table";
                title = "TrueNAS alerts (not dismissed)";
                gridPos = at 0 23 24 7;
                targets = [ ];
              }
              // {
                targets = [
                  {
                    refId = "A";
                    datasource = prometheus;
                    expr = "truenas_alert";
                    instant = true;
                    format = "table";
                  }
                ];
                transformations = [
                  {
                    id = "organize";
                    options = {
                      excludeByName = lib.genAttrs [ "Time" "Value" "__name__" "instance" "job" "host" ] (_: true);
                      indexByName = {
                        level = 0;
                        klass = 1;
                        message = 2;
                      };
                    };
                  }
                ];
              }
            )
          ];
        };
      in
      {
        key = "monitoring-truenas";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.truenas = {
          url = lib.mkOption {
            type = lib.types.str;
            example = "wss://nas.example.com/api/current";
            description = "TrueNAS' JSON-RPC API (websocket); by its certificate's name, so TLS is checked.";
          };
          apiKeyFile = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "An API key of a user with the Read-only Administrator privilege; null leaves TrueNAS unpolled.";
          };
        };

        config = lib.mkIf (cfg.apiKeyFile != null) {
          systemd.services.truenas-exporter = {
            description = "Prometheus exporter for TrueNAS' API";
            wantedBy = [ "multi-user.target" ];
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            environment = {
              TRUENAS_URL = cfg.url;
              TRUENAS_API_KEY_FILE = "%d/api-key";
              PORT = toString port;
            };
            serviceConfig = {
              ExecStart = exporter;
              LoadCredential = [ "api-key:${cfg.apiKeyFile}" ];
              Restart = "always";
              RestartSec = 30;
              DynamicUser = true;
              ProtectSystem = "strict";
              ProtectHome = true;
              PrivateTmp = true;
              NoNewPrivileges = true;
            };
          };

          monitoring = {
            scrape.truenas.port = port;

            server.grafana.dashboards.nas-storage = storage;

            rules.truenas = [
              {
                alert = "TrueNasApiUnreachable";
                expr = "truenas_up == 0 or absent(truenas_up)";
                for = "30m";
                labels.severity = "warning";
                annotations.summary = "The TrueNAS API can't be polled (journalctl -u truenas-exporter on the monitoring VM)";
              }
              {
                alert = "PoolUnhealthy";
                expr = "truenas_pool_healthy == 0";
                for = "5m";
                labels.severity = "critical";
                annotations.summary = "Pool {{ $labels.pool }} isn't healthy";
              }
              {
                # TITAN sits at 85 % already, where TrueNAS' own notice starts.
                alert = "PoolAlmostFull";
                expr = "truenas_pool_allocated_bytes / truenas_pool_size_bytes > 0.9";
                for = "1h";
                labels.severity = "warning";
                annotations.summary = "Pool {{ $labels.pool }} is {{ $value | humanizePercentage }} full";
              }
              {
                alert = "ScrubFoundErrors";
                expr = "truenas_pool_scrub_errors > 0";
                labels.severity = "critical";
                annotations.summary = "The last scrub of {{ $labels.pool }} found {{ $value }} errors";
              }
              {
                # TrueNAS scrubs every 35 days by default.
                alert = "ScrubOverdue";
                expr = "time() - truenas_pool_scrub_end_timestamp_seconds > 45 * 86400";
                labels.severity = "warning";
                annotations.summary = "{{ $labels.pool }} hasn't been scrubbed in 45 days";
              }
              {
                # WD Red: rated up to 65 °C; NVMe drives throttle around 70 °C.
                alert = "DiskHot";
                expr = ''truenas_disk_temperature_celsius{type="HDD"} > 55 or truenas_disk_temperature_celsius{type="SSD"} > 70'';
                for = "15m";
                labels.severity = "warning";
                annotations.summary = "NAS disk {{ $labels.disk }} ({{ $labels.serial }}) is at {{ $value }} °C";
              }
              {
                alert = "TrueNasAlert";
                expr = ''truenas_alert{level=~"WARNING|ERROR|CRITICAL|ALERT|EMERGENCY"}'';
                for = "10m";
                labels.severity = "warning";
                annotations.summary = "TrueNAS: {{ $labels.message }}";
              }
            ];
          };
        };
      };
  };
}
