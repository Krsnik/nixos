{ self, ... }: {
  flake = {
    # Metrics of a *arr app (queue, library, indexers, health checks) through exportarr, declared by the app's module.
    # exportarr reads the API key from the app's own config.xml, so there is no key to keep in sync.
    nixosModules.monitoring-exportarr =
      { config, lib, ... }:
      let
        cfg = config.monitoring.exportarr;
        exporter = "exportarr-${cfg.app}";

        # grafana.com has none for Prowlarr.
        appDashboards = {
          sonarr = {
            id = 12530;
            revision = 2;
            hash = "sha256-SRAc9g9Xo06eBmUUzIX7ETBhvfMTTt3f1NSC5/ehFls=";
          };
          radarr = {
            id = 12896;
            revision = 1;
            hash = "sha256-MGLFgQhMoCB6hD/uci+NfN6q4tssWbsfqINpQsrlF7s=";
          };
        };
      in
      {
        key = "monitoring-exportarr";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.exportarr = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.submodule {
              options = {
                app = lib.mkOption {
                  type = lib.types.enum [
                    "radarr"
                    "sonarr"
                    "prowlarr"
                  ];
                  description = "The app, also its systemd unit and Prometheus job.";
                };
                url = lib.mkOption {
                  type = lib.types.str;
                  example = "http://127.0.0.1:7878";
                  description = "The app's API, from this machine.";
                };
                configFile = lib.mkOption {
                  type = lib.types.str;
                  description = "The app's config.xml, which holds its API key.";
                };
              };
            }
          );
          default = null;
          description = "Export this machine's *arr app.";
        };

        config = lib.mkIf (cfg != null) {
          services.prometheus.exporters.${exporter} = {
            enable = true;
            inherit (cfg) url;
            # The file is the app's (0640 or 0644); as a credential, systemd reads it as root.
            environment.CONFIG = "%d/config.xml";
          };

          systemd.services."prometheus-${exporter}-exporter" = {
            after = [ "${cfg.app}.service" ];
            wants = [ "${cfg.app}.service" ];
            # The app's state is on its NVMe-oF volume.
            unitConfig.RequiresMountsFor = [ (dirOf cfg.configFile) ];
            serviceConfig.LoadCredential = [ "config.xml:${cfg.configFile}" ];
          };

          monitoring = {
            scrape.${cfg.app}.port = config.services.prometheus.exporters.${exporter}.port;

            dashboards = lib.optionalAttrs (appDashboards ? ${cfg.app}) {
              ${cfg.app} = appDashboards.${cfg.app};
            };

            rules.arr = [
              {
                alert = "ArrHealthIssue";
                # What the app's System → Status page lists, except what never calls for action in the app:
                # - UpdateCheck, ServerSideNotificationService: updates come through nixpkgs, not the app.
                # - IndexerStatusCheck, IndexerLongTermStatusCheck: a single public indexer failing is normal.
                #   When it matters, all of them are down, and IndexerSearchCheck/IndexerRssCheck fire (nothing gets grabbed).
                expr = ''{__name__=~"(radarr|sonarr|prowlarr)_system_health_issues", source!~"UpdateCheck|ServerSideNotificationService|IndexerStatusCheck|IndexerLongTermStatusCheck"} > 0'';
                for = "1h";
                labels.severity = "warning";
                annotations.summary = "{{ $labels.instance }}: {{ $labels.message }}";
              }
            ];
          };
        };
      };
  };
}
