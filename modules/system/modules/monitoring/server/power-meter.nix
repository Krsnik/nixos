{ self, ... }: {
  flake = {
    # A myStrom WiFi switch as a portable power meter: its local API (/report), turned into metrics by the json exporter.
    # What was plugged in when is marked in Grafana, as an annotation over the time range; nothing here names a device.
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

        inherit (self.lib.grafana)
          dashboard
          timeseries
          panel
          instant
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

        average = "avg_over_time(power_meter_watts[$__range])";
        # The counter restarts whenever the switch is plugged in again, which increase() expects.
        kWh = "increase(power_meter_energy_watt_seconds_total[$__range]) / 3.6e6";
        # Average watts to kWh per year: 8766 h / 1000.
        kWhPerYear = "${average} * 8.766";

        powerMeter =
          dashboard {
            uid = "power-meter";
            title = "Power meter";
            from = "now-24h";
            # As often as the switch is polled.
            refresh = "10s";
            panels = [
              (stat "Now" (at 0 0 6 4) "watt" "power_meter_watts")
              (stat "Average" (at 6 0 6 4) "watt" average)
              (stat "Lowest" (at 12 0 6 4) "watt" "min_over_time(power_meter_watts[$__range])")
              (stat "Highest" (at 18 0 6 4) "watt" "max_over_time(power_meter_watts[$__range])")
              (stat "Used" (at 0 4 6 4) "kwatth" kWh)
              (stat "Cost" (at 6 4 6 4) "currencyEUR" "${kWh} * $price")
              (stat "Per year at this average" (at 12 4 6 4) "kwatth" kWhPerYear)
              (stat "Cost per year at this average" (at 18 4 6 4) "currencyEUR" "${kWhPerYear} * $price")
              (timeseries "Power" (at 0 8 24 11) "watt" [
                {
                  expr = "power_meter_watts";
                  legend = "power";
                }
              ])
              # The marked measurements; a click opens its time range, so the numbers above are that device's.
              {
                type = "annolist";
                title = "Measurements (Ctrl+drag over the power graph to add one)";
                gridPos = at 0 23 12 9;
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
                gridPos = at 0 19 24 4;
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
              (timeseries "Temperature at the switch" (at 12 23 12 9) "celsius" [
                {
                  expr = "power_meter_temperature_celsius";
                  legend = "temperature";
                }
              ])
            ];
          }
          // {
            templating.list = [
              {
                name = "price";
                label = "Price per kWh (€)";
                type = "textbox";
                query = cfg.pricePerKWh;
                current = {
                  text = cfg.pricePerKWh;
                  value = cfg.pricePerKWh;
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
            description = "The dashboard's initial electricity price in euros per kWh, editable there.";
          };
        };

        config = lib.mkIf (cfg.address != null) {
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
                scrape_interval = "10s";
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

          monitoring.server.grafana.dashboards.power-meter = powerMeter;
        };
      };
  };
}
