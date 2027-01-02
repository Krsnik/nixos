{ self, ... }: {
  flake = {
    # What a machine offers the monitoring server, declared where it is known: a service's module names its metrics
    # endpoint, probes and alert rules next to the service. The server collects them from all machines
    # (lib.monitoring.machines), like the reverse proxy collects vhosts. Declaring a metrics port also opens it,
    # to the monitoring server only.
    nixosModules.monitored =
      { config, lib, ... }:
      let
        cfg = config.monitoring;

        # Plain rule data, written as Prometheus/Loki rule YAML.
        ruleGroupsOption =
          description:
          lib.mkOption {
            type = with lib.types; attrsOf (listOf (attrsOf anything));
            default = { };
            inherit description;
          };
      in
      {
        key = "monitored";

        imports = [ self.nixosModules.firewall-from ];

        options.monitoring = {
          address = lib.mkOption {
            type = with lib.types; nullOr str;
            default = self.inventory.${config.networking.hostName}.ip or null;
            defaultText = "self.inventory.<hostname>.ip";
            description = "The address the monitoring server reaches this machine at.";
          };

          host = lib.mkOption {
            type = lib.types.str;
            default = config.networking.hostName;
            defaultText = "the hostname";
            description = "The machine this one runs on; a microVM's hypervisor, a host itself.";
          };

          mayBeOff = lib.mkEnableOption "not alerting when this machine can't be scraped, e.g. a PC that is switched off";

          serverEnabled = lib.mkOption {
            type = lib.types.bool;
            readOnly = true;
            default = self.lib.monitoring.serverEnabled self.nixosConfigurations;
            defaultText = "whether the monitoring sandbox is enabled on some host";
            description = ''
              Whether a monitoring server runs. Metrics endpoints only it needs can be switched off without one,
              and vhosts only hide their metrics paths (scraped directly) while it does.
            '';
          };

          serverAddress = lib.mkOption {
            type = with lib.types; nullOr str;
            default = self.inventory.monitoring.ip or null;
            defaultText = "self.inventory.monitoring.ip";
            description = "The monitoring server's address: the only source allowed to scrape this machine.";
          };

          scrape = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  port = lib.mkOption {
                    type = lib.types.port;
                    description = "The port serving the metrics.";
                  };
                  path = lib.mkOption {
                    type = lib.types.str;
                    default = "/metrics";
                    description = "The path serving the metrics.";
                  };
                  honorLabels = lib.mkEnableOption ''
                    keeping the `instance` and `host` labels the metrics bring, for an endpoint that relays other machines'
                    metrics (e.g. the NAS' through the graphite exporter)
                  '';
                };
              }
            );
            default = { };
            example.node.port = 9100;
            description = "Metrics endpoints on this machine, by Prometheus job name.";
          };

          probes = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  module = lib.mkOption {
                    type = lib.types.enum [
                      "https"
                      "icmp"
                      "dns"
                      "tcp"
                      "tcp_tls"
                    ];
                    description = "The blackbox exporter module that probes the target (see the monitoring-blackbox module).";
                  };
                  target = lib.mkOption {
                    type = lib.types.str;
                    description = "What the module probes: a URL for https, a host for icmp, host:port otherwise.";
                  };
                };
              }
            );
            default = { };
            example."mail-smtps" = {
              module = "tcp_tls";
              target = "mail.example.com:465";
            };
            description = "Black-box checks of what this machine offers, made by the monitoring server; their history is the uptime.";
          };

          probeVirtualHosts = lib.mkEnableOption "an https probe for each nginx vhost of this machine" // {
            default = true;
          };

          rules = ruleGroupsOption "Prometheus alerting rules about this machine's metrics, by group name.";

          logRules = ruleGroupsOption "Loki (LogQL) alerting rules about this machine's logs, by group name.";

          dashboards = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  id = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "The dashboard's id on grafana.com.";
                  };
                  revision = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "Its revision; pinned, like any download.";
                  };
                  hash = lib.mkOption {
                    type = lib.types.str;
                    description = "The download's hash (`nix store prefetch-file <url>`).";
                  };
                };
              }
            );
            default = { };
            example.postgres = {
              id = 9628;
              revision = 8;
              hash = "sha256-...";
            };
            description = "Community dashboards (grafana.com) for this machine's metrics, by name; Grafana shows each once.";
          };

          builtDashboards = lib.mkOption {
            type = with lib.types; attrsOf (attrsOf anything);
            default = { };
            description = ''
              Dashboards built in Nix (Grafana's JSON model, see lib.grafana) for this machine's metrics, by name; for
              apps grafana.com has none for. Grafana shows each once.
            '';
          };

          logs = lib.mkEnableOption "shipping this machine's journal to the monitoring server's Loki";

          # The monitoring server probes the internet only from home. A machine at another site probes its own, and the results are pushed (remote write) rather than scraped: buffered while it's cut off, they fill the gap afterwards.
          internetProbe = {
            enable = lib.mkEnableOption "probing the internet from this machine, for a machine at another site than the monitoring server (needs the agent)";
            urls = lib.mkOption {
              type = with lib.types; listOf str;
              # Like the monitoring server's own probe: explicitly without rate limits.
              default = [ "https://api.ipify.org" ];
              description = "HTTPS URLs on the internet to fetch; this machine's internet is down when none answers.";
            };
          };
        };

        config = lib.mkMerge [
          (lib.mkIf (cfg.scrape != { }) {
            assertions = [
              {
                assertion = cfg.address != null && cfg.serverAddress != null;
                message = "monitoring: ${config.networking.hostName} declares metrics, but its address or the monitoring server's is unknown.";
              }
            ];

            networking.firewall.allowedTCPPortsFrom.${cfg.serverAddress} = lib.mapAttrsToList (
              _: scrape: scrape.port
            ) cfg.scrape;
          })

          # Per-service uptime for free: whatever this machine serves over https is probed under the vhost's name.
          (lib.mkIf (cfg.probeVirtualHosts && config.services.nginx.enable) {
            monitoring.probes =
              lib.mapAttrs
                (name: _: {
                  module = "https";
                  target = "https://${name}";
                })
                (lib.filterAttrs (_: vhost: !vhost.default && vhost.forceSSL) config.services.nginx.virtualHosts);
          })
        ];
      };
  };
}
