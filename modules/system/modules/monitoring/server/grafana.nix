{ self, ... }: {
  flake = {
    # Dashboards over Prometheus, Loki and Alertmanager, all provisioned: data sources and dashboards come from here,
    # nothing is clicked together. Sign-in is Keycloak (OIDC) when configured, a local admin otherwise.
    nixosModules.monitoring-grafana =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server.grafana;
        port = 3000;

        # The probes of the services, without the internet probes (their own row).
        services = ''probe_success{probe!~"internet-.*"}'';

        # What the machines declare to probe, except the internet probes (their own row).
        declaredProbes = lib.filter (probe: !lib.hasPrefix "internet-" probe) (
          lib.unique (
            lib.concatMap (m: lib.attrNames m.probes) (lib.attrValues config.monitoring.server.machines)
          )
        );

        inherit (self.lib.grafana)
          prometheus
          panel
          upDown
          instant
          ;

        # The history of the alerts Prometheus evaluated, from its ALERTS series: what fired when, how often and for how long.
        # The Watchdog always fires, so it's left out. Loki's log alerts aren't in ALERTS.
        alerts =
          let
            firingAt =
              offset:
              ''max by (alertname, instance, severity) (ALERTS{alertstate="firing", alertname!="Watchdog"}${offset})'';
            firing = firingAt "";
            at = x: y: w: h: {
              inherit
                x
                y
                w
                h
                ;
            };
          in
          self.lib.grafana.dashboard {
            uid = "alerts";
            title = "Alerts";
            from = "now-30d";
            panels = [
              (panel {
                type = "state-timeline";
                title = "Firing alerts";
                gridPos = at 0 0 24 12;
                targets = [
                  {
                    expr = firing;
                    legend = "{{alertname}} {{instance}}";
                  }
                ];
                fieldConfig = {
                  color.mode = "fixed";
                  color.fixedColor = "red";
                };
                options = {
                  showValue = "never";
                  mergeValues = true;
                };
              })
              (panel {
                type = "timeseries";
                title = "Firing alerts by severity";
                gridPos = at 0 12 24 8;
                targets = [
                  {
                    expr = "count by (severity) (${firing})";
                    legend = "{{severity}}";
                  }
                ];
                fieldConfig = {
                  unit = "short";
                  custom.stacking.mode = "normal";
                  custom.fillOpacity = 30;
                };
              })
              (instant (panel {
                type = "bargauge";
                title = "Times fired in this time range";
                gridPos = at 0 20 12 12;
                # A minute firing that wasn't firing the minute before is a start.
                targets = [
                  {
                    expr = "sort_desc(sum by (alertname) (count_over_time((${firing} unless ${firingAt " offset 1m"})[$__range:1m])))";
                    legend = "{{alertname}}";
                  }
                ];
                fieldConfig.unit = "short";
                options = {
                  orientation = "horizontal";
                  displayMode = "basic";
                };
              }))
              (instant (panel {
                type = "bargauge";
                title = "Hours firing in this time range";
                gridPos = at 12 20 12 12;
                description = "Summed over instances: two machines firing for an hour count as two hours.";
                targets = [
                  {
                    expr = "sort_desc(sum by (alertname) (count_over_time(${firing}[$__range:1m])) / 60)";
                    legend = "{{alertname}}";
                  }
                ];
                fieldConfig.unit = "h";
                options = {
                  orientation = "horizontal";
                  displayMode = "basic";
                };
              }))
            ];
          };

        # Uptime of every service and of the internet, and every machine's resources side by side to find what
        # coincides with a slowdown.
        overview = self.lib.grafana.dashboard {
          uid = "overview";
          title = "Overview";
          panels = [
            (panel {
              type = "state-timeline";
              title = "Internet";
              gridPos = {
                x = 0;
                y = 0;
                w = 24;
                h = 3;
              };
              targets = [
                {
                  # One row per site; this machine's probes are home's.
                  expr = ''label_replace(max by (instance) (probe_success{probe=~"internet-.*"}), "instance", "home", "instance", "${config.networking.hostName}")'';
                  legend = "{{instance}}";
                }
              ];
              fieldConfig = upDown;
            })
            (panel {
              type = "state-timeline";
              title = "Services";
              gridPos = {
                x = 0;
                y = 3;
                w = 16;
                h = 14;
              };
              targets = [
                {
                  expr = services;
                  legend = "{{probe}}";
                }
              ];
              fieldConfig = upDown;
            })
            # Each service's state right now next to its history, whatever the time range: in the timeline a recovery or a
            # fresh failure is only a sliver at the right edge. Down and no data sort first.
            (instant (panel {
              type = "table";
              title = "Now and uptime in this time range";
              description = "Now is the latest probe (at the end of the time range) of every service declared on a monitored machine; a service probed from several places is down if any of them fails, no data means its probe stopped reporting. Uptime is over the whole time range.";
              gridPos = {
                x = 16;
                y = 3;
                w = 8;
                h = 14;
              };
              targets = [
                {
                  # Every declared probe gets a row, -1 when it has no recent result (the probe stopped, or never ran).
                  expr = lib.concatStringsSep " or " (
                    [ "min by (probe) (${services})" ]
                    ++ map (probe: ''label_replace(vector(-1), "probe", "${probe}", "", "")'') declaredProbes
                  );
                  legend = "{{probe}}";
                  format = "table";
                }
                {
                  expr = "avg by (probe) (avg_over_time(${services}[$__range]))";
                  legend = "{{probe}}";
                  format = "table";
                }
              ];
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
                      probe = "Service";
                      "Value #A" = "Now";
                      "Value #B" = "Uptime";
                    };
                    indexByName = {
                      probe = 0;
                      "Value #A" = 1;
                      "Value #B" = 2;
                    };
                  };
                }
              ];
              options = {
                showHeader = true;
                sortBy = [
                  {
                    displayName = "Now";
                    desc = false;
                  }
                ];
              };
              overrides = [
                {
                  matcher = {
                    id = "byName";
                    options = "Now";
                  };
                  properties = [
                    {
                      id = "mappings";
                      value = upDown.mappings ++ [
                        {
                          type = "value";
                          options."-1" = {
                            text = "no data";
                            color = "orange";
                          };
                        }
                      ];
                    }
                    {
                      id = "custom.cellOptions";
                      value.type = "color-background";
                    }
                    {
                      id = "custom.width";
                      value = 80;
                    }
                  ];
                }
                {
                  matcher = {
                    id = "byName";
                    options = "Uptime";
                  };
                  properties = [
                    {
                      id = "unit";
                      value = "percentunit";
                    }
                    {
                      id = "decimals";
                      value = 2;
                    }
                    {
                      id = "custom.cellOptions";
                      value.type = "color-text";
                    }
                    {
                      id = "custom.width";
                      value = 80;
                    }
                    {
                      id = "thresholds";
                      value = {
                        mode = "absolute";
                        steps = [
                          {
                            color = "red";
                            value = null;
                          }
                          {
                            color = "yellow";
                            value = 0.99;
                          }
                          {
                            color = "green";
                            value = 0.999;
                          }
                        ];
                      };
                    }
                  ];
                }
              ];
            }))
            (panel {
              type = "timeseries";
              title = "Memory used";
              gridPos = {
                x = 0;
                y = 17;
                w = 12;
                h = 10;
              };
              targets = [
                {
                  expr = "node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes";
                  legend = "{{instance}}";
                }
                {
                  # The NAS (TrueNAS' Netdata through graphite); most of it is the ZFS ARC.
                  expr = ''netdata_truenas_meminfo{dimension="total"} - ignoring(chart, dimension) netdata_truenas_meminfo{dimension="available"}'';
                  legend = "{{instance}}";
                }
              ];
              fieldConfig.unit = "bytes";
            })
            (panel {
              type = "timeseries";
              title = "CPU busy";
              gridPos = {
                x = 12;
                y = 17;
                w = 12;
                h = 10;
              };
              targets = [
                {
                  expr = ''1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[$__rate_interval]))'';
                  legend = "{{instance}}";
                }
                {
                  expr = ''netdata_truenas_cpu_usage{dimension="cpu"} / 100'';
                  legend = "{{instance}}";
                }
              ];
              fieldConfig = {
                unit = "percentunit";
                max = 1;
              };
            })
            (panel {
              type = "timeseries";
              title = "Disk I/O wait";
              gridPos = {
                x = 0;
                y = 27;
                w = 12;
                h = 10;
              };
              targets = [
                {
                  expr = ''avg by (instance) (rate(node_cpu_seconds_total{mode="iowait"}[$__rate_interval]))'';
                  legend = "{{instance}}";
                }
              ];
              fieldConfig.unit = "percentunit";
            })
            (panel {
              type = "timeseries";
              title = "Internet latency";
              gridPos = {
                x = 12;
                y = 27;
                w = 12;
                h = 10;
              };
              targets = [
                {
                  expr = ''label_replace(probe_duration_seconds{probe=~"internet-.*"}, "instance", "home", "instance", "${config.networking.hostName}")'';
                  legend = "{{instance}}: {{target}}";
                }
              ];
              fieldConfig.unit = "s";
            })
          ];
        };

        # A grafana.com dashboard, its data source inputs (`''${DS_PROMETHEUS}` and the like) bound to ours.
        community =
          name:
          {
            id,
            revision,
            hash,
          }:
          pkgs.runCommand "${name}.json"
            {
              src = pkgs.fetchurl {
                url = "https://grafana.com/api/dashboards/${toString id}/revisions/${toString revision}/download";
                inherit hash;
              };
            }
            ''
              sed -E 's/\$\{DS_[A-Z0-9_]+\}/${prometheus.uid}/g' "$src" > $out
            '';

        # The ones built in Nix, here (dashboards option) and on the machines (monitoring.builtDashboards), and the
        # community ones the machines declare (monitoring.dashboards).
        dashboards = pkgs.linkFarm "grafana-dashboards" (
          lib.mapAttrs' (
            name: dashboard:
            lib.nameValuePair "${name}.json" (pkgs.writeText "${name}.json" (builtins.toJSON dashboard))
          ) (cfg.dashboards // self.lib.monitoring.builtDashboards config.monitoring.server.machines)
          // lib.mapAttrs' (name: dashboard: lib.nameValuePair "${name}.json" (community name dashboard)) (
            self.lib.monitoring.dashboards config.monitoring.server.machines
          )
        );
      in
      {
        key = "monitoring-grafana";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.grafana = {
          dashboards = lib.mkOption {
            type = with lib.types; attrsOf (attrsOf anything);
            default = { };
            description = "Dashboards built in Nix (Grafana's JSON model, see lib.grafana), by file name.";
          };

          domain = lib.mkOption {
            type = lib.types.str;
            example = "grafana.example.com";
            description = "The name Grafana is reached under (through the reverse proxy).";
          };

          proxyAddress = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "The reverse proxy's address, the only source allowed to reach Grafana.";
          };

          secretKeyFile = lib.mkOption {
            type = lib.types.str;
            description = "File with Grafana's secret key (signs cookies, encrypts stored secrets), readable by grafana.";
          };

          adminPasswordFile = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "File with the local admin's password, readable by grafana; for signing in without OIDC.";
          };

          oidc = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  issuer = lib.mkOption {
                    type = lib.types.str;
                    example = "https://auth.example.com/realms/example";
                    description = "The Keycloak realm's URL.";
                  };
                  clientId = lib.mkOption {
                    type = lib.types.str;
                    default = "grafana";
                    description = "The realm's client for Grafana: a public client with PKCE, so no secret.";
                  };
                };
              }
            );
            default = null;
            description = "Sign-in through Keycloak. Everyone the realm lets in is an admin.";
          };
        };

        config = {
          monitoring.server.grafana.dashboards = { inherit overview alerts; };

          assertions = [
            {
              assertion = cfg.oidc != null || cfg.adminPasswordFile != null;
              message = "monitoring-grafana: set oidc or adminPasswordFile, or nobody can sign in.";
            }
          ];

          services.grafana = {
            enable = true;

            settings = {
              server = {
                http_addr = "0.0.0.0";
                http_port = port;
                inherit (cfg) domain;
                root_url = "https://${cfg.domain}/";
              };

              security = {
                secret_key = "$__file{${cfg.secretKeyFile}}";
                cookie_secure = true;
                admin_password = lib.mkIf (cfg.adminPasswordFile != null) "$__file{${cfg.adminPasswordFile}}";
              };

              analytics = {
                reporting_enabled = false;
                check_for_updates = false;
                check_for_plugin_updates = false;
              };

              auth.disable_login_form = cfg.oidc != null;

              "auth.generic_oauth" = lib.mkIf (cfg.oidc != null) {
                enabled = true;
                name = "Keycloak";
                client_id = cfg.oidc.clientId;
                use_pkce = true;
                scopes = "openid profile email";
                auth_url = "${cfg.oidc.issuer}/protocol/openid-connect/auth";
                token_url = "${cfg.oidc.issuer}/protocol/openid-connect/token";
                api_url = "${cfg.oidc.issuer}/protocol/openid-connect/userinfo";
                signout_redirect_url = "${cfg.oidc.issuer}/protocol/openid-connect/logout";
                login_attribute_path = "preferred_username";
                # A JMESPath literal. Grafana's INI parser strips the outer quotes,
                # without them it looks up a claim named `Admin` and falls back to Viewer.
                role_attribute_path = "\"'Admin'\"";
                allow_assign_grafana_admin = true;
                auto_login = true;
              };
            };

            provision = {
              enable = true;

              datasources.settings = {
                apiVersion = 1;
                deleteDatasources = [ ];
                datasources = [
                  {
                    name = "Prometheus";
                    inherit (prometheus) type uid;
                    url = "http://127.0.0.1:${toString config.services.prometheus.port}";
                    isDefault = true;
                  }
                  {
                    name = "Loki";
                    type = "loki";
                    uid = "loki";
                    url = "http://127.0.0.1:${toString config.services.loki.configuration.server.http_listen_port}";
                  }
                  {
                    name = "Alertmanager";
                    type = "alertmanager";
                    uid = "alertmanager";
                    url = "http://127.0.0.1:${toString config.services.prometheus.alertmanager.port}";
                    jsonData.implementation = "prometheus";
                  }
                ];
              };

              dashboards.settings.providers = [
                {
                  name = "nix";
                  options.path = dashboards;
                  # Changes belong in Nix; the UI can't save over them.
                  allowUiUpdates = false;
                }
              ];
            };
          };

          networking.firewall.allowedTCPPortsFrom = lib.mkIf (cfg.proxyAddress != null) {
            ${cfg.proxyAddress} = [ port ];
          };

          monitoring.scrape.grafana.port = port;
        };
      };
  };
}
