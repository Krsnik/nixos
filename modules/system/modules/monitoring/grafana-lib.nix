{ lib, ... }: {
  # Building blocks for dashboards written in Nix (the Overview, the NAS), as plain data in Grafana's JSON model.
  flake.lib.grafana = rec {
    # The provisioned Prometheus data source.
    prometheus = {
      type = "prometheus";
      uid = "prometheus";
    };

    # A panel at x/y with width w and height h (a row is 24 wide). `targets` are PromQL queries with their legend.
    panel =
      {
        type,
        title,
        gridPos,
        targets,
        fieldConfig ? { },
        options ? { },
        description ? null,
      }:
      {
        inherit
          type
          title
          gridPos
          options
          ;
        datasource = prometheus;
        fieldConfig = {
          defaults = fieldConfig;
          overrides = [ ];
        };
        targets = lib.imap0 (i: target: {
          refId = lib.elemAt lib.upperChars i;
          datasource = prometheus;
          inherit (target) expr;
          legendFormat = target.legend;
        }) targets;
      }
      // lib.optionalAttrs (description != null) { inherit description; };

    # A time series of `targets`, the common case.
    timeseries =
      title: gridPos: unit: targets:
      panel {
        type = "timeseries";
        inherit title gridPos targets;
        fieldConfig.unit = unit;
      };

    # 0/1 shown as down/up.
    upDown = {
      mappings = [
        {
          type = "value";
          options = {
            "0" = {
              text = "down";
              color = "red";
            };
            "1" = {
              text = "up";
              color = "green";
            };
          };
        }
      ];
    };

    # A dashboard of `panels`, the last 7 days by default.
    dashboard =
      {
        uid,
        title,
        panels,
        from ? "now-7d",
      }:
      {
        inherit uid title panels;
        schemaVersion = 39;
        time = {
          inherit from;
          to = "now";
        };
      };
  };
}
