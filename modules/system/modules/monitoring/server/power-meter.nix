{ self, ... }: {
  flake = {
    # A myStrom WiFi switch as a portable power meter: its local API (/report), turned into metrics by the json exporter.
    # What was plugged in when, and the price, are marked in Grafana as annotations over a time range (tags `device` and
    # `price`); nothing here names a device. power-meter-exporter.py measures them.
    nixosModules.monitoring-power-meter =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server.powerMeter;
        exporter = config.services.prometheus.exporters.json;
        grafana = config.monitoring.server.grafana;

        inherit (self.lib.grafana)
          dashboard
          timeseries
          panel
          instant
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

        # One number over the dashboard's time range.
        stat =
          title: gridPos: unit: expr:
          instant (panel {
            type = "stat";
            inherit title gridPos;
            targets = [
              {
                inherit expr;
                legend = title;
              }
            ];
            fieldConfig = {
              inherit unit;
              decimals = 2;
            };
            options.reduceOptions.calcs = [ "lastNotNull" ];
          });

        runtimeDir = "power-meter-exporter";

        scrapeInterval = 10;
        marksPort = 7980;
        marksExporter = pkgs.writers.writePython3 "power-meter-exporter" { flakeIgnore = [ "E501" ]; } (
          builtins.readFile (
            self.lib.rootPath "modules/system/modules/monitoring/server/power-meter-exporter.py"
          )
        );
        # The exporter as a data source: it measures the annotated ranges, and tells the time for the dashboard's $now.
        measurements = {
          type = "prometheus";
          uid = "power-meter";
        };

        baseConfig = pkgs.writeText "json-exporter.json" (
          builtins.toJSON {
            modules.mystrom.metrics = [
              {
                name = "power_meter_watts";
                help = "Power drawn through the switch";
                path = "{ .power }";
              }
              {
                name = "power_meter_energy_watt_seconds_total";
                help = "Energy since the switch was plugged in";
                path = "{ .energy_since_boot }";
                valuetype = "counter";
              }
              {
                name = "power_meter_relay_on";
                help = "Whether the switch is on";
                path = "{ .relay }";
              }
              {
                name = "power_meter_temperature_celsius";
                help = "Ambient temperature, compensated by the switch";
                path = "{ .temperature }";
              }
            ];
          }
        );

        # The price at every moment: the one marked in Grafana, else the dashboard's. The marks are read as of $now, they
        # apply to the past. Where two overlap, the higher counts.
        price =
          let
            mark = value: "power_meter_price_${value} @ $now";
          in
          "(max(${mark "per_kwh"} and ${mark "start"} <= time() * 1000 and ${mark "end"} > time() * 1000) or vector($price))";

        # 1 when no device is selected: "All" is the regex `()`, which matches only the empty string.
        all = ''(label_replace(vector(1), "all", "yes", "none", "$device") and on(all) label_replace(vector(1), "all", "yes", "", ""))'';
        device = name: ''power_meter_device_${name}{device=~"$device"} @ $now'';

        # Asked of the exporter, over the dashboard's time range: see there.
        measure = name: ''${name}{device=~"''${device:regex}", price="''${price:raw}"}[''${__range_s}s]'';
        fromExporter =
          p:
          p
          // {
            datasource = measurements;
            targets = map (t: t // { datasource = measurements; }) p.targets;
          };
        total =
          title: gridPos: unit: name:
          fromExporter (stat title gridPos unit (measure "total_${name}"));

        # One row per device. Columns: title, unit, the exporter's name.
        devices =
          let
            columns = [
              {
                title = "Measured";
                unit = "h";
                name = "hours";
              }
              {
                title = "Average";
                unit = "watt";
                name = "average";
              }
              {
                title = "Used";
                unit = "kwatth";
                name = "used";
              }
              {
                title = "Cost";
                unit = "currencyEUR";
                name = "cost";
              }
              {
                title = "Per year";
                unit = "kwatth";
                name = "year";
              }
              {
                title = "Cost per year";
                unit = "currencyEUR";
                name = "year_cost";
              }
            ];
            value = i: "Value #${lib.elemAt lib.upperChars i}";
          in
          gridPos:
          fromExporter (
            instant (panel {
              type = "table";
              title = "Devices";
              description = "The measurements (tag device) within the time range. Per year: at the average draw.";
              inherit gridPos;
              targets = map (column: {
                expr = measure "device_${column.name}";
                legend = column.title;
                format = "table";
              }) columns;
              transformations = [
                {
                  id = "merge";
                  options = { };
                }
                {
                  id = "organize";
                  options = {
                    excludeByName.Time = true;
                    renameByName = {
                      device = "Device";
                    }
                    // lib.listToAttrs (lib.imap0 (i: column: lib.nameValuePair (value i) column.title) columns);
                    indexByName = {
                      device = 0;
                    }
                    // lib.listToAttrs (lib.imap0 (i: _: lib.nameValuePair (value i) (i + 1)) columns);
                  };
                }
              ];
              overrides = map (column: {
                matcher = {
                  id = "byName";
                  options = column.title;
                };
                properties = [
                  {
                    id = "unit";
                    value = column.unit;
                  }
                  {
                    id = "decimals";
                    value = 2;
                  }
                ];
              }) columns;
              options.sortBy = [
                {
                  displayName = "Used";
                  desc = true;
                }
              ];
            })
          );

        powerMeter =
          dashboard {
            uid = "power-meter";
            title = "Power meter";
            from = "now-24h";
            # As often as the switch is polled.
            refresh = "10s";
            panels = [
              (stat "Now" (at 0 0 6 4) "watt" "power_meter_watts")
              (total "Average" (at 6 0 6 4) "watt" "average")
              (total "Lowest" (at 12 0 6 4) "watt" "lowest")
              (total "Highest" (at 18 0 6 4) "watt" "highest")
              (total "Used" (at 0 4 6 4) "kwatth" "used")
              (total "Cost" (at 6 4 6 4) "currencyEUR" "cost")
              (total "Per year at this average" (at 12 4 6 4) "kwatth" "year")
              (total "Cost per year at this average" (at 18 4 6 4) "currencyEUR" "year_cost")
              (timeseries "Power" (at 0 8 24 11) "watt" [
                {
                  # Of a selected device, only its measurements.
                  expr = "power_meter_watts and on() (${all} or on() (${device "start"} <= time() * 1000 and ${device "end"} > time() * 1000))";
                  legend = "power";
                }
              ])
              (devices (at 0 19 24 8))
              # The annotations; a click opens its time range, so the numbers above are that measurement's.
              {
                type = "annolist";
                title = "Measurements and prices (Ctrl+drag over the power graph: name + tag device, or 0.27 + tag price)";
                gridPos = at 0 31 12 9;
                options = {
                  onlyFromThisDashboard = true;
                  onlyInTimeRange = false;
                  limit = 100;
                  navigateToPanel = false;
                  navigateBefore = "0s";
                  navigateAfter = "0s";
                  showTags = true;
                  showTime = true;
                  showUser = false;
                };
              }
              # Tells 0 W because the switch is off from 0 W because the device draws nothing; a gap is an unplugged switch.
              (panel {
                type = "state-timeline";
                title = "Switch";
                gridPos = at 0 27 24 4;
                targets = [
                  {
                    expr = "power_meter_relay_on";
                    legend = "switch";
                  }
                ];
                fieldConfig.mappings = [
                  {
                    type = "value";
                    options = {
                      "0" = {
                        text = "off";
                        color = "red";
                      };
                      "1" = {
                        text = "on";
                        color = "green";
                      };
                    };
                  }
                ];
              })
              (timeseries "Temperature at the switch" (at 12 31 12 9) "celsius" [
                {
                  expr = "power_meter_temperature_celsius";
                  legend = "temperature";
                }
              ])
              (timeseries "Price per kWh" (at 0 40 24 6) "currencyEUR" [
                {
                  expr = price;
                  legend = "price";
                }
              ])
            ];
          }
          // {
            templating.list = [
              {
                name = "price";
                label = "Price per kWh (€) where none is marked";
                type = "textbox";
                query = cfg.pricePerKWh;
                current = {
                  text = cfg.pricePerKWh;
                  value = cfg.pricePerKWh;
                };
              }
              # The time the dashboard was loaded, whatever its time range. Prometheus can't tell: Grafana has it evaluate
              # variables at the end of the time range.
              {
                name = "now";
                type = "query";
                datasource = measurements;
                query = {
                  query = "query_result(now)";
                  refId = "now";
                };
                regex = "/ ([0-9]+)/";
                refresh = 1;
                hide = 2;
                skipUrlSync = true;
              }
              {
                name = "device";
                label = "Device";
                type = "query";
                datasource = prometheus;
                query = {
                  query = "query_result(power_meter_device_start @ $now)";
                  refId = "device";
                };
                regex = ''/device="([^"]*)"/'';
                refresh = 1;
                sort = 1;
                multi = true;
                includeAll = true;
                allValue = "()";
                current = {
                  text = "All";
                  value = "$__all";
                };
              }
            ];
          };
      in
      {
        key = "monitoring-power-meter";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.powerMeter = {
          address = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "The myStrom switch's address; null leaves it out.";
          };
          tokenFile = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "The API token set in the switch's web interface; null when it has none.";
          };
          pricePerKWh = lib.mkOption {
            type = lib.types.str;
            default = "0.30";
            description = "The dashboard's initial electricity price in euros per kWh, editable there; ranges marked in Grafana have their own.";
          };
        };

        config = lib.mkIf (cfg.address != null) {
          assertions = [
            {
              assertion = grafana.adminPasswordFile != null;
              message = "monitoring-power-meter: set monitoring.server.grafana.adminPasswordFile, the annotations are read with it.";
            }
          ];

          services.prometheus = {
            exporters.json = {
              enable = true;
              listenAddress = "127.0.0.1";
              configFile = if cfg.tokenFile == null then baseConfig else "/run/${runtimeDir}/config.json";
            };

            # Not monitoring.scrape: the switch is no machine, and is polled often enough to see short peaks.
            # TargetDown leaves this job out, the switch is unplugged whenever it moves.
            scrapeConfigs = [
              {
                job_name = "power-meter";
                scrape_interval = "${toString scrapeInterval}s";
                metrics_path = "/probe";
                params = {
                  module = [ "mystrom" ];
                  target = [ "http://${cfg.address}/report" ];
                };
                static_configs = [
                  {
                    targets = [ "127.0.0.1:${toString exporter.port}" ];
                    labels.instance = "power-meter";
                  }
                ];
              }
              {
                job_name = "power-meter-marks";
                static_configs = [
                  {
                    targets = [ "127.0.0.1:${toString marksPort}" ];
                    labels.instance = "power-meter";
                  }
                ];
              }
            ];
          };

          # The exporter takes headers only from its config, so the token is put in when it starts.
          systemd.services.prometheus-json-exporter.serviceConfig = lib.mkIf (cfg.tokenFile != null) {
            LoadCredential = [ "token:${cfg.tokenFile}" ];
            RuntimeDirectory = runtimeDir;
            RuntimeDirectoryMode = "0700";
            ExecStartPre = pkgs.writeShellScript "power-meter-config" ''
              umask 077
              ${lib.getExe pkgs.jq} --rawfile token "$CREDENTIALS_DIRECTORY/token" \
                '.modules.mystrom.headers.Token = ($token | rtrimstr("\n"))' \
                ${baseConfig} > "$RUNTIME_DIRECTORY/config.json"
            '';
          };

          systemd.services.power-meter-exporter = {
            description = "Metrics of the power meter's annotations in Grafana";
            wantedBy = [ "multi-user.target" ];
            environment = {
              GRAFANA_URL = "http://127.0.0.1:${toString config.services.grafana.settings.server.http_port}";
              PROMETHEUS_URL = "http://127.0.0.1:${toString config.services.prometheus.port}";
              GRAFANA_PASSWORD_FILE = "%d/grafana";
              DASHBOARD = "power-meter";
              SCRAPE_INTERVAL = toString scrapeInterval;
              PORT = toString marksPort;
            };
            serviceConfig = {
              ExecStart = marksExporter;
              LoadCredential = [ "grafana:${grafana.adminPasswordFile}" ];
              DynamicUser = true;
              Restart = "on-failure";
              RestartSec = 10;
            };
          };

          services.grafana.provision.datasources.settings.datasources = [
            {
              name = "Power meter";
              inherit (measurements) type uid;
              url = "http://127.0.0.1:${toString marksPort}";
            }
          ];

          monitoring.server.grafana.dashboards.power-meter = powerMeter;
        };
      };
  };
}
