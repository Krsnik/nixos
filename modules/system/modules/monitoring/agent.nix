{ self, ... }: {
  flake = {
    # On every server and microVM: system metrics (node_exporter, including the state of every systemd unit) and the
    # journal shipped to Loki, together with the alerts about them.
    nixosModules.monitoring-agent =
      { config, lib, ... }:
      let
        cfg = config.monitoring;
        node = config.services.prometheus.exporters.node;

        # Filesystems that are someone else's: memory, the host's store (virtiofs) and the NAS' shares
        # (the NAS reports its own pools).
        localFilesystems = ''fstype!~"tmpfs|ramfs|devtmpfs|overlay|squashfs|nsfs|virtiofs|nfs4?|fuse.*"'';
      in
      {
        key = "monitoring-agent";

        imports = [
          self.nixosModules.monitored
          self.nixosModules.monitoring-integrations
        ];

        assertions = [
          {
            assertion = cfg.serverAddress != null;
            message = "monitoring-agent: the monitoring server's address is unknown, so the journal has nowhere to go.";
          }
        ];

        services.prometheus.exporters.node = {
          enable = true;
          enabledCollectors = [ "systemd" ];
        };

        services.alloy.enable = true;
        environment.etc."alloy/journal.alloy".text = ''
          loki.source.journal "journal" {
            forward_to    = [loki.write.server.receiver]
            relabel_rules = loki.relabel.journal.rules
            // Without it, a fresh start (e.g. a microVM's empty /var) would send the whole journal again.
            max_age       = "12h"
            labels        = {
              instance = ${builtins.toJSON config.networking.hostName},
              host     = ${builtins.toJSON cfg.host},
            }
          }

          loki.relabel "journal" {
            forward_to = []

            rule {
              source_labels = ["__journal__systemd_unit"]
              target_label  = "unit"
            }
            rule {
              source_labels = ["__journal_syslog_identifier"]
              target_label  = "identifier"
            }
            rule {
              source_labels = ["__journal_priority_keyword"]
              target_label  = "level"
            }
          }

          loki.write "server" {
            endpoint {
              url = "http://${cfg.serverAddress}:3100/loki/api/v1/push"
            }
          }
        '';

        monitoring = {
          logs = true;

          scrape.node.port = node.port;

          dashboards.node-exporter-full = {
            id = 1860;
            revision = 46;
            hash = "sha256-5Y3cXcU11MkB+U2pZIvD49Wue2946Y4YW86LKJlhzqM=";
          };

          rules.node = [
            {
              alert = "FilesystemAlmostFull";
              expr = "100 * (1 - node_filesystem_avail_bytes{${localFilesystems}} / node_filesystem_size_bytes) > 85";
              for = "10m";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: {{ $labels.mountpoint }} is {{ $value | humanize }}% full";
            }
            {
              alert = "FilesystemFillsWithin24h";
              # Only once it's somewhat full: a nearly empty disk being written to isn't news.
              expr = ''
                predict_linear(node_filesystem_avail_bytes{${localFilesystems}}[6h], 24 * 3600) < 0
                and node_filesystem_avail_bytes / node_filesystem_size_bytes < 0.4
              '';
              for = "1h";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: {{ $labels.mountpoint }} fills up within a day at this rate";
            }
            {
              alert = "SystemdUnitFailed";
              expr = ''node_systemd_unit_state{state="failed"} == 1'';
              for = "5m";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: {{ $labels.name }} failed";
            }
            {
              alert = "MemoryLow";
              expr = "node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes < 0.1";
              for = "15m";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: less than 10% of the memory is available";
            }
            {
              alert = "SwapHigh";
              expr = "node_memory_SwapTotal_bytes > 0 and 1 - node_memory_SwapFree_bytes / node_memory_SwapTotal_bytes > 0.8";
              for = "15m";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: more than 80% of the swap is used";
            }
            {
              alert = "OomKill";
              expr = "increase(node_vmstat_oom_kill[15m]) > 0";
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: the kernel killed a process for lack of memory";
            }
          ];

          logRules.storage = [
            {
              alert = "NfsServerNotResponding";
              expr = ''sum by (instance) (count_over_time({identifier="kernel"} |~ "nfs: server .* not responding" [5m])) > 0'';
              labels.severity = "warning";
              annotations.summary = "{{ $labels.instance }}: the NFS server doesn't respond";
            }
            {
              alert = "BlockDeviceIoError";
              # NVMe-oF volumes show up as nvme devices; a dropped link ends in I/O errors on them.
              expr = ''sum by (instance) (count_over_time({identifier="kernel"} |~ "I/O error, dev " [5m])) > 0'';
              labels.severity = "critical";
              annotations.summary = "{{ $labels.instance }}: I/O errors on a block device";
            }
          ];
        };
      };
  };
}
