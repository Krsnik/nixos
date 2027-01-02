{ self, ... }: {
  flake = {
    # The monitoring server: Prometheus (metrics, alert rules), the blackbox exporter (probes), Loki (logs, log alert rules),
    # Alertmanager (notifications) and Grafana (dashboards). Each is its own module;
    # this one holds what they share: the machines to watch and the retention.
    nixosModules.monitoring-server = { lib, ... }: {
      key = "monitoring-server";

      imports = [
        self.nixosModules.monitored
        self.nixosModules.monitoring-prometheus
        self.nixosModules.monitoring-blackbox
        self.nixosModules.monitoring-loki
        self.nixosModules.monitoring-alertmanager
        self.nixosModules.monitoring-grafana
        self.nixosModules.monitoring-graphite
        self.nixosModules.monitoring-truenas
        self.nixosModules.monitoring-power-meter
        self.nixosModules.monitoring-energy
      ];

      options.monitoring.server = {
        machines = lib.mkOption {
          type = with lib.types; attrsOf (attrsOf anything);
          default = self.lib.monitoring.machines self.nixosConfigurations;
          defaultText = "every host and microVM of this flake that imports nixosModules.monitored";
          description = "What each machine declares (lib.monitoring.machine), by name.";
        };

        retention = {
          metricsSize = lib.mkOption {
            type = lib.types.str;
            default = "10GB";
            example = "70GB";
            description = ''
              How much Prometheus keeps, however old; past it, the oldest metrics go first. Leave room on the volume:
              compaction writes the new block before it deletes the old ones.
            '';
          };
          logs = lib.mkOption {
            type = lib.types.str;
            default = "720h";
            description = "How long Loki keeps logs (a multiple of 24h).";
          };
        };
      };
    };
  };
}
