{ self, ... }: {
  flake = {
    # All known power draw in one dashboard: what reports its own, added up, and below it the power meter, which measures
    # single devices. The meter is never part of the sum, it may be plugged into anything, a source included.
    nixosModules.monitoring-energy =
      { config, lib, ... }:
      let
        cfg = config.monitoring.server.powerMeter;
        inherit (self.lib.grafana)
          dashboard
          timeseries
          panel
          table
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

        # The power meter's exporter as a data source: it measures the annotated ranges, and tells the time for $now.
        measurements = {
          type = "prometheus";
          uid = "power-meter";
        };

        # The price at every moment: the one marked in Grafana, else the dashboard's. The marks are read as of $now, they
        # apply to the past. Where two overlap, the higher counts.
        price =
          let
            mark = value: "power_meter_price_${value} @ $now";
          in
          "(max(${mark "per_kwh"} and ${mark "start"} <= time() * 1000 and ${mark "end"} > time() * 1000) or vector($price))";

        # In watts, one series each. They must not overlap. The CPUs' counters wrap after minutes, which rate() takes
        # for a reset and so misses a little (about 2 %).
        sources = {
          # With the work of its VMs. Pushed once a minute (docs/services/energy.md).
          "NAS CPU" = ''sum(rate(rapl_energy_microjoules{instance="nas", zone="package"}[10m])) / 1e6'';
          "Server GPU" = ''sum(nvidia_smi_power_draw_watts{instance="hypervisor-gpu"})'';
          "PC CPU" = ''sum(rate(node_rapl_package_joules_total{instance="pc"}[2m]))'';
          "PC GPU" = ''sum(nvidia_smi_power_draw_watts{instance="pc"})'';
        };
        allWatts = lib.concatStringsSep " or " (
          lib.mapAttrsToList (name: expr: ''label_replace(${expr}, "source", "${name}", "", "")'') sources
        );
        # Those selected at the top: PromQL can't select by a label it has just set, so they are marked and joined.
        watts = ''sum by (source) (label_replace(${allWatts}, "shown", "yes", "source", "$source") * on(shown) group_left() label_replace(vector(1), "shown", "yes", "", ""))'';

        # Added up minute by minute, so time without data counts as nothing, and each minute costs what it did then.
        kWh = "sum_over_time((${watts})[$__range:1m]) / 60 / 1000";
        cost = "sum_over_time((${watts} * on() group_left() ${price})[$__range:1m]) / 60 / 1000";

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

        # One row per device.
        devices =
          gridPos:
          fromExporter (table {
            title = "Devices";
            description = "The measurements (tag device) within the time range. Per year: at the average draw.";
            inherit gridPos;
            key = "device";
            keyTitle = "Device";
            sortBy = "Used";
            columns = [
              {
                title = "Measured";
                unit = "h";
                expr = measure "device_hours";
              }
              {
                title = "Average";
                unit = "watt";
                expr = measure "device_average";
              }
              {
                title = "Used";
                unit = "kwatth";
                expr = measure "device_used";
              }
              {
                title = "Cost";
                unit = "currencyEUR";
                expr = measure "device_cost";
              }
              {
                title = "Per year";
                unit = "kwatth";
                expr = measure "device_year";
              }
              {
                title = "Cost per year";
                unit = "currencyEUR";
                expr = measure "device_year_cost";
              }
            ];
          });

        energy =
          dashboard {
            # Not "energy": the marked ranges belong to the dashboard with this uid, and would go with it.
            uid = "power-meter";
            title = "Energy";
            from = "now-24h";
            # The power meter is polled more often, but the sums are heavy.
            refresh = "30s";
            panels = [
              (stat "Now" (at 0 0 8 4) "watt" "sum(${watts})")
              (stat "Used" (at 8 0 8 4) "kwatth" "sum(${kWh})")
              (stat "Cost" (at 16 0 8 4) "currencyEUR" "sum(${cost})")
              (lib.recursiveUpdate
                (timeseries "Power" (at 0 4 24 11) "watt" [
                  {
                    expr = watts;
                    legend = "{{source}}";
                  }
                ])
                {
                  description = "What the chips report. Disks, fans, mainboards, memory, screens and the power supplies' losses are missing.";
                  fieldConfig.defaults = {
                    min = 0;
                    custom = {
                      stacking.mode = "normal";
                      fillOpacity = 30;
                    };
                  };
                }
              )
              (table {
                title = "Sources";
                description = "Within the time range. The average is over the time a source was on.";
                gridPos = at 0 15 12 8;
                key = "source";
                keyTitle = "Source";
                sortBy = "Used";
                columns = [
                  {
                    title = "On";
                    unit = "h";
                    expr = "count_over_time((${watts})[$__range:1m]) / 60";
                  }
                  {
                    title = "Average";
                    unit = "watt";
                    expr = "avg_over_time((${watts})[$__range:1m])";
                  }
                  {
                    title = "Used";
                    unit = "kwatth";
                    expr = kWh;
                  }
                  {
                    title = "Cost";
                    unit = "currencyEUR";
                    expr = cost;
                  }
                ];
              })
              (timeseries "Price per kWh" (at 12 15 12 8) "currencyEUR" [
                {
                  expr = price;
                  legend = "price";
                }
              ])

              {
                type = "row";
                title = "Power meter (not part of the sum)";
                gridPos = at 0 23 24 1;
                collapsed = false;
                panels = [ ];
              }
              (stat "Now" (at 0 24 3 4) "watt" "power_meter_watts")
              (total "Average" (at 3 24 3 4) "watt" "average")
              (total "Lowest" (at 6 24 3 4) "watt" "lowest")
              (total "Highest" (at 9 24 3 4) "watt" "highest")
              (total "Used" (at 12 24 3 4) "kwatth" "used")
              (total "Cost" (at 15 24 3 4) "currencyEUR" "cost")
              (total "Per year" (at 18 24 3 4) "kwatth" "year")
              (total "Cost per year" (at 21 24 3 4) "currencyEUR" "year_cost")
              (timeseries "Power at the meter" (at 0 28 24 11) "watt" [
                {
                  # Of a selected device, only its measurements.
                  expr = "power_meter_watts and on() (${all} or on() (${device "start"} <= time() * 1000 and ${device "end"} > time() * 1000))";
                  legend = "power";
                }
              ])
              (devices (at 0 39 24 8))
              # Tells 0 W because the switch is off from 0 W because the device draws nothing; a gap is an unplugged switch.
              (panel {
                type = "state-timeline";
                title = "Switch";
                gridPos = at 0 47 24 4;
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
              # The annotations; a click opens its time range, so the numbers above are that measurement's.
              {
                type = "annolist";
                title = "Measurements and prices (Ctrl+drag over a graph: name + tag device, or 0.27 + tag price)";
                gridPos = at 0 51 24 9;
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
              {
                name = "source";
                label = "Source";
                type = "custom";
                query = lib.concatStringsSep "," (lib.attrNames sources);
                multi = true;
                includeAll = true;
                allValue = ".*";
                current = {
                  text = "All";
                  value = "$__all";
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
                label = "Power meter: device";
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
        key = "monitoring-energy";

        imports = [
          self.nixosModules.monitoring-graphite
          self.nixosModules.monitoring-power-meter
        ];

        # The prices and devices marked in Grafana come from the power meter's exporter.
        config = lib.mkIf (cfg.address != null) {
          monitoring.server.grafana.dashboards = { inherit energy; };
        };
      };
  };
}
