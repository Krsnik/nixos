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
        overrides ? [ ],
        transformations ? [ ],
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
          inherit overrides;
        };
        # Anything else in a target (format, instant) is passed on as it is.
        targets = lib.imap0 (
          i: target:
          {
            refId = lib.elemAt lib.upperChars i;
            datasource = prometheus;
            inherit (target) expr;
            legendFormat = target.legend;
          }
          // removeAttrs target [
            "expr"
            "legend"
          ]
        ) targets;
      }
      // lib.optionalAttrs (description != null) { inherit description; }
      // lib.optionalAttrs (transformations != [ ]) { inherit transformations; };

    # A time series of `targets`, the common case.
    timeseries =
      title: gridPos: unit: targets:
      panel {
        type = "timeseries";
        inherit title gridPos targets;
        fieldConfig.unit = unit;
      };

    # The panel's queries as instant queries: one value at the end of the time range (or over it with $__range).
    instant = p: p // { targets = map (t: t // { instant = true; }) p.targets; };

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

    # A dashboard of `panels`, the last 7 days by default, reloading itself while it is open.
    dashboard =
      {
        uid,
        title,
        panels,
        from ? "now-7d",
        refresh ? "1m",
      }:
      {
        inherit
          uid
          title
          panels
          refresh
          ;
        schemaVersion = 39;
        time = {
          inherit from;
          to = "now";
        };
      };
  };
}
