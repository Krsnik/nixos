{ self, lib, ... }:
let
  inherit (self.lib) monitoring;

  # Two machines on one host; both declare the same rule group, as every agent does.
  machines = {
    a = {
      address = "10.0.0.1";
      host = "h";
      scrape.node = {
        port = 9100;
        path = "/metrics";
        honorLabels = false;
      };
      probes.web = {
        module = "https";
        target = "https://a.example.com";
      };
      rules.g = [ { alert = "X"; } ];
      logRules = { };
      dashboards.d = {
        id = 1;
        revision = 1;
        hash = "h";
      };
      builtDashboards = { };
      logs = true;
    };
    b = {
      address = "10.0.0.2";
      host = "h";
      scrape = {
        node = {
          port = 9100;
          path = "/metrics";
          honorLabels = false;
        };
        app = {
          port = 8080;
          path = "/m";
          honorLabels = true;
        };
      };
      probes = { };
      rules.g = [ { alert = "X"; } ];
      logRules = { };
      dashboards.d = {
        id = 1;
        revision = 1;
        hash = "h";
      };
      builtDashboards = { };
      logs = false;
    };
  };

  jobNamed = name: configs: lib.findFirst (config: config.job_name == name) null configs;

  failures = lib.runTests {
    testScrapeOneJobPerName = {
      expr = map (config: config.job_name) (monitoring.scrapeConfigs machines);
      expected = [
        "app"
        "node"
      ];
    };
    testScrapeHonorLabelsOnlyWhereAsked = {
      expr = map (config: config.honor_labels or false) (monitoring.scrapeConfigs machines);
      expected = [
        true
        false
      ];
    };
    testScrapeTargetLabels = {
      expr = (jobNamed "app" (monitoring.scrapeConfigs machines)).static_configs;
      expected = [
        {
          targets = [ "10.0.0.2:8080" ];
          labels = {
            instance = "b";
            host = "h";
            __metrics_path__ = "/m";
          };
        }
      ];
    };
    testProbeThroughExporter =
      let
        job = jobNamed "probe-https" (
          monitoring.probeConfigs {
            inherit machines;
            exporter = "127.0.0.1:9115";
          }
        );
      in
      {
        expr = {
          inherit (job) params static_configs;
          address = (lib.last job.relabel_configs).replacement;
        };
        expected = {
          params.module = [ "https" ];
          static_configs = [
            {
              targets = [ "https://a.example.com" ];
              labels = {
                probe = "web";
                instance = "a";
                host = "h";
              };
            }
          ];
          address = "127.0.0.1:9115";
        };
      };
    testRuleGroupsDeclaredTwiceKeptOnce = {
      expr = monitoring.ruleGroups (m: m.rules) machines;
      expected = [
        {
          name = "g";
          rules = [ { alert = "X"; } ];
        }
      ];
    };
    testRuleGroupsThatDifferFail = {
      expr =
        (builtins.tryEval (
          builtins.deepSeq (monitoring.ruleGroups (m: m.rules) (
            machines
            // {
              c = machines.b // {
                rules.g = [ { alert = "Y"; } ];
              };
            }
          )) true
        )).success;
      expected = false;
    };
    testDashboardsDeclaredTwiceKeptOnce = {
      expr = monitoring.dashboards machines;
      expected.d = {
        id = 1;
        revision = 1;
        hash = "h";
      };
    };
    testDashboardsThatDifferFail = {
      expr =
        (builtins.tryEval (
          builtins.deepSeq (monitoring.dashboards (
            machines
            // {
              c = machines.b // {
                dashboards.d.revision = 2;
              };
            }
          )) true
        )).success;
      expected = false;
    };
    testLogSources = {
      expr = monitoring.logSources machines;
      expected = [ "10.0.0.1" ];
    };
  };
in
{
  perSystem = { pkgs, ... }: {
    checks = {
      monitoring-lib = pkgs.runCommand "monitoring-lib" { } (
        if failures == [ ] then
          "touch $out"
        else
          ''
            echo ${lib.escapeShellArg (builtins.toJSON failures)} >&2
            exit 1
          ''
      );
    }
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      # The whole path on two machines: the agent's metrics and journal reach the server, the rules of both load,
      # the Watchdog reaches the dead man's switch and Grafana serves the provisioned dashboards.
      monitoring = pkgs.testers.runNixOSTest {
        name = "monitoring";

        defaults =
          { config, nodes, ... }:
          {
            imports = [ self.nixosModules.monitoring-agent ];
            monitoring = {
              address = config.networking.primaryIPAddress;
              serverAddress = nodes.server.networking.primaryIPAddress;
            };
          };

        nodes = {
          server =
            { nodes, ... }:
            {
              imports = [ self.nixosModules.monitoring-server ];
              virtualisation.memorySize = 2048;
              environment.systemPackages = [ pkgs.jq ];

              monitoring.server = {
                machines = lib.mapAttrs (_: monitoring.machine) nodes;
                internet.urls = [ ];
                alerting.watchdogUrlFile = "${pkgs.writeText "watchdog-url" "http://${nodes.client.networking.primaryIPAddress}:8080/watchdog"}";
                grafana = {
                  domain = "grafana.test";
                  secretKeyFile = "${pkgs.writeText "grafana-secret-key" "test-secret-key"}";
                  adminPasswordFile = "${pkgs.writeText "grafana-admin-password" "test-password"}";
                };
              };
            };

          # Stands in for the dead man's switch: http.server logs every request to the journal.
          client = {
            networking.firewall.allowedTCPPorts = [ 8080 ];
            systemd.services.watchdog-sink = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${pkgs.python3}/bin/python3 -m http.server 8080";
            };
          };
        };

        testScript = ''
          start_all()

          for unit in ["prometheus", "loki", "alertmanager", "grafana"]:
              server.wait_for_unit(f"{unit}.service")
          client.wait_for_unit("alloy.service")

          with subtest("the client's metrics are scraped under its machine name"):
              server.wait_until_succeeds(
                  "curl -sfG http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=up{job=\"node\",instance=\"client\"}'"
                  " | jq -e '.data.result[0].value[1] == \"1\"'"
              )

          with subtest("the rule groups of all machines load, each once"):
              server.succeed(
                  "curl -sf http://127.0.0.1:9090/api/v1/rules"
                  " | jq -e '[.data.groups[].name] | sort == [\"node\", \"probes\", \"scrape\", \"watchdog\"]'"
              )
              server.wait_until_succeeds(
                  "curl -sf http://127.0.0.1:3100/prometheus/api/v1/rules | jq -e '[.data.groups[].name] == [\"storage\"]'"
              )

          with subtest("the client's journal reaches Loki"):
              client.succeed("logger -t monitoring-test hello-loki")
              server.wait_until_succeeds(
                  "curl -sfG http://127.0.0.1:3100/loki/api/v1/query_range"
                  " --data-urlencode 'query={instance=\"client\"} |= \"hello-loki\"'"
                  " | jq -e '.data.result | length > 0'"
              )

          with subtest("the Watchdog reaches the dead man's switch"):
              client.wait_until_succeeds("journalctl -u watchdog-sink | grep -q 'POST /watchdog'", timeout=180)

          with subtest("Grafana serves the provisioned dashboards"):
              server.wait_until_succeeds(
                  "curl -sf -u admin:test-password http://127.0.0.1:3000/api/dashboards/uid/overview"
                  " | jq -e '.dashboard.title == \"Overview\"'"
              )
        '';
      };
    };
  };
}
