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

        prometheus = {
          type = "prometheus";
          uid = "prometheus";
        };

        # A dashboard panel; `targets` are PromQL queries with their legend.
        panel =
          {
            type,
            title,
            gridPos,
            targets,
            fieldConfig ? { },
            options ? { },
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
          };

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

        # Uptime of every service and of the internet, and every machine's resources side by side to find what
        # coincides with a slowdown.
        overview = {
          uid = "overview";
          title = "Overview";
          schemaVersion = 39;
          time = {
            from = "now-7d";
            to = "now";
          };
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
                  expr = ''max(probe_success{probe=~"internet-.*"})'';
                  legend = "internet";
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
                  expr = ''probe_success{probe!~"internet-.*"}'';
                  legend = "{{probe}}";
                }
              ];
              fieldConfig = upDown;
            })
            (panel {
              type = "bargauge";
              title = "Uptime in this time range";
              gridPos = {
                x = 16;
                y = 3;
                w = 8;
                h = 14;
              };
              targets = [
                {
                  expr = "avg by (probe) (avg_over_time(probe_success[$__range]))";
                  legend = "{{probe}}";
                }
              ];
              options.reduceOptions.calcs = [ "lastNotNull" ];
              fieldConfig = {
                unit = "percentunit";
                min = 0.9;
                max = 1;
                decimals = 2;
                thresholds = {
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
              };
            })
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
                  expr = ''probe_duration_seconds{probe=~"internet-.*"}'';
                  legend = "{{target}}";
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

        # What the machines declare (monitoring.dashboards), and the overview of them all.
        dashboards = pkgs.linkFarm "grafana-dashboards" (
          {
            "overview.json" = pkgs.writeText "overview.json" (builtins.toJSON overview);
          }
          // lib.mapAttrs' (name: dashboard: lib.nameValuePair "${name}.json" (community name dashboard)) (
            self.lib.monitoring.dashboards config.monitoring.server.machines
          )
        );
      in
      {
        key = "monitoring-grafana";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.grafana = {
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
                role_attribute_path = "'Admin'";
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
