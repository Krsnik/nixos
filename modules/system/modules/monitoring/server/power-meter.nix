{ self, ... }: {
  flake = {
    # A myStrom WiFi switch as a portable power meter: its local API (/report), turned into metrics by the json exporter.
    # What was plugged in when, and the price, are marked in Grafana as annotations over a time range (tags `device` and
    # `price`); nothing here names a device. power-meter-exporter.py measures them. Shown by monitoring-energy.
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

        runtimeDir = "power-meter-exporter";

        scrapeInterval = 10;
        marksPort = 7980;
        marksExporter = pkgs.writers.writePython3 "power-meter-exporter" { flakeIgnore = [ "E501" ]; } (
          builtins.readFile (
            self.lib.rootPath "modules/system/modules/monitoring/server/power-meter-exporter.py"
          )
        );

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
              # Where the ranges are marked (monitoring-energy).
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
              type = "prometheus";
              uid = "power-meter";
              url = "http://127.0.0.1:${toString marksPort}";
            }
          ];
        };
      };
  };
}
