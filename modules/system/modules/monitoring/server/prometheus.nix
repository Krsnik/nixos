{ self, ... }: {
  flake = {
    # Scrapes what every machine declares (monitoring.scrape, monitoring.probes) and evaluates their alert rules.
    nixosModules.monitoring-prometheus =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server;
        prometheus = config.services.prometheus;
        alertmanager = config.services.prometheus.alertmanager;
        blackbox = config.services.prometheus.exporters.blackbox;
        mayBeOff = lib.attrNames (lib.filterAttrs (_: m: m.mayBeOff) cfg.machines);
      in
      {
        key = "monitoring-prometheus";

        imports = [ self.nixosModules.monitored ];

        services.prometheus = {
          enable = true;
          # Machines at another site push their internet probes (monitoring.internetProbe).
          extraFlags = [
            "--web.enable-remote-write-receiver"
            # Without a time limit next to it, only the size counts.
            "--storage.tsdb.retention.size=${cfg.retention.metricsSize}"
          ];

          globalConfig = {
            scrape_interval = "30s";
            evaluation_interval = "30s";
          };

          scrapeConfigs =
            self.lib.monitoring.scrapeConfigs cfg.machines
            ++ self.lib.monitoring.probeConfigs {
              inherit (cfg) machines;
              exporter = "127.0.0.1:${toString blackbox.port}";
            };

          ruleFiles = [
            (pkgs.writeText "rules.json" (
              builtins.toJSON { groups = self.lib.monitoring.ruleGroups (m: m.rules) cfg.machines; }
            ))
          ];

          alertmanagers = [
            { static_configs = [ { targets = [ "127.0.0.1:${toString alertmanager.port}" ]; } ]; }
          ];
        };

        networking.firewall.allowedTCPPortsFrom =
          lib.genAttrs (self.lib.monitoring.metricSources cfg.machines)
            (_: [
              prometheus.port
            ]);

        monitoring = {
          scrape.prometheus.port = prometheus.port;

          rules.scrape = [
            {
              alert = "TargetDown";
              # The power meter is unplugged whenever it moves.
              expr = ''up{job!="power-meter", instance!~"${lib.concatStringsSep "|" mayBeOff}"} == 0'';
              for = "5m";
              labels.severity = "critical";
              annotations.summary = "{{ $labels.instance }}: {{ $labels.job }} can't be scraped";
            }
          ];

          # Always firing. Alertmanager sends it to an outside dead man's switch, which notifies once it stops arriving:
          # the monitoring itself is down, or the hypervisor it runs on.
          rules.watchdog = [
            {
              alert = "Watchdog";
              expr = "vector(1)";
              labels.severity = "none";
              annotations.summary = "Alerting works.";
            }
          ];
        };
      };
  };
}
