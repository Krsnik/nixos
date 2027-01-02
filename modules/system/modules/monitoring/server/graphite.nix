{ self, ... }: {
  flake = {
    # Machines that can't run the agent but push their metrics in Graphite's format: TrueNAS' reporting (Netdata)
    # sends `<prefix>.<hostname>.<chart type>.<chart>.<dimension>`. The graphite exporter turns that into metrics named
    # by the chart type, labelled with the machine (`instance`, `host`), chart and dimension, e.g.
    # `netdata_disk{instance="nas", chart="sda", dimension="reads"}`.
    nixosModules.monitoring-graphite =
      { config, lib, ... }:
      let
        cfg = config.monitoring.server.graphite;
        exporter = config.services.prometheus.exporters.graphite;

        inherit (self.lib.grafana) dashboard timeseries;
        at = x: y: w: h: {
          inherit
            x
            y
            w
            h
            ;
        };
        # Netdata's units: disk and NFS I/O in KiB/s, network in kilobit/s (sent is negative), busy in ms per second.
        nas = dashboard {
          uid = "nas";
          title = "NAS";
          panels = [
            (timeseries "CPU" (at 0 0 8 8) "percent" [
              {
                expr = ''netdata_truenas_cpu_usage{dimension="cpu"}'';
                legend = "all cores";
              }
            ])
            (timeseries "CPU temperature" (at 8 0 8 8) "celsius" [
              {
                expr = ''netdata_cputemp{dimension="cpu"}'';
                legend = "cpu";
              }
            ])
            (timeseries "Load" (at 16 0 8 8) "short" [
              {
                expr = ''netdata_system{chart="load"}'';
                legend = "{{dimension}}";
              }
            ])
            (timeseries "Memory" (at 0 8 12 8) "bytes" [
              {
                expr = ''netdata_truenas_meminfo{dimension="total"} - ignoring(chart, dimension) netdata_truenas_meminfo{dimension="available"}'';
                legend = "used";
              }
              {
                expr = ''netdata_truenas_arcstats{dimension="size"}'';
                legend = "of it the ZFS ARC";
              }
              {
                expr = ''netdata_truenas_meminfo{dimension="total"}'';
                legend = "total";
              }
            ])
            (timeseries "ARC hit ratio (demand data)" (at 12 8 12 8) "percentunit" [
              {
                expr = ''netdata_truenas_arcstats{dimension="ddhit"} / ignoring(chart, dimension) (netdata_truenas_arcstats{dimension="ddhit"} + ignoring(chart, dimension) netdata_truenas_arcstats{dimension="ddmis"})'';
                legend = "hit ratio";
              }
            ])
            (timeseries "Disk I/O" (at 0 16 12 9) "KiBs" [
              {
                expr = "netdata_truenas_disk_stats";
                legend = "{{chart}} {{dimension}}";
              }
            ])
            (timeseries "Disk busy" (at 12 16 12 9) "ms" [
              {
                expr = "netdata_truenas_disk_stats_busy";
                legend = "{{chart}}";
              }
            ])
            (timeseries "Network" (at 0 25 12 8) "Kbits" [
              {
                expr = ''netdata_net{chart!~"vnet.*"}'';
                legend = "{{chart}} {{dimension}}";
              }
            ])
            (timeseries "NFS server I/O" (at 12 25 12 8) "KiBs" [
              {
                expr = ''netdata_nfsd{chart="io"}'';
                legend = "{{dimension}}";
              }
            ])
            # The TrueNAS VMs from the outside ("nixos" is hypervisor), e.g. while a VM's own metrics are unreachable.
            (timeseries "VMs: CPU (100 = one core)" (at 0 33 8 8) "percent" [
              {
                expr = ''sum by (vm) (netdata_cgroup_qemu{chart="cpu"})'';
                legend = "{{vm}}";
              }
            ])
            (timeseries "VMs: memory" (at 8 33 8 8) "mbytes" [
              {
                expr = ''netdata_cgroup_qemu{chart="mem_usage", dimension="ram"}'';
                legend = "{{vm}}";
              }
            ])
            (timeseries "VMs: waiting on I/O (pressure, 60 s)" (at 16 33 8 8) "percent" [
              {
                expr = ''netdata_cgroup_qemu{chart="io_some_pressure", dimension="some_60"}'';
                legend = "{{vm}}";
              }
            ])
          ];
        };
      in
      {
        key = "monitoring-graphite";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.graphite.sources = lib.mkOption {
          type = with lib.types; listOf str;
          default = [ self.inventory.nas.ip ];
          defaultText = "[ self.inventory.nas.ip ]";
          description = "Addresses allowed to push Graphite metrics.";
        };

        config = {
          services.prometheus.exporters.graphite = {
            enable = true;
            # Regexes, not globs: the glob matcher drops the 5-part pattern once a 6-part one is there too.
            mappingSettings.mappings =
              let
                parts = n: "^${lib.concatStringsSep "\\." (lib.replicate n "([^.]+)")}$";
              in
              [
                # Not Netdata's: the CPU's energy counter, pushed by a cron job on the NAS (docs/services/energy.md).
                {
                  match = "^[^.]+\\.([^.]+)\\.rapl\\.([^.]+)\\.energy_uj$";
                  match_type = "regex";
                  name = "rapl_energy_microjoules";
                  labels = {
                    instance = "\${1}";
                    host = "\${1}";
                    zone = "\${2}";
                  };
                }
                # The NAS' VMs (cgroup_qemu_<id><name>), with the VM's name as a label rather than in the metric's name.
                {
                  match = "^([^.]+)\\.([^.]+)\\.cgroup_qemu_[0-9]+([^.]+)\\.([^.]+)\\.([^.]+)$";
                  match_type = "regex";
                  name = "netdata_cgroup_qemu";
                  labels = {
                    instance = "\${2}";
                    host = "\${2}";
                    vm = "\${3}";
                    chart = "\${4}";
                    dimension = "\${5}";
                  };
                }
                # Charts with a family, e.g. truenas_disk_stats.ops.<disk>.read_ops.
                {
                  match = parts 6;
                  match_type = "regex";
                  name = "netdata_\${3}_\${4}";
                  labels = {
                    instance = "\${2}";
                    host = "\${2}";
                    chart = "\${5}";
                    dimension = "\${6}";
                  };
                }
                {
                  match = parts 5;
                  match_type = "regex";
                  name = "netdata_\${3}";
                  labels = {
                    # The hostname set on the sender, which names the machine.
                    instance = "\${2}";
                    host = "\${2}";
                    chart = "\${4}";
                    dimension = "\${5}";
                  };
                }
              ];
          };

          networking.firewall.allowedTCPPortsFrom = lib.genAttrs cfg.sources (_: [ exporter.graphitePort ]);

          monitoring = {
            # The metrics carry their own machine; without honorLabels they'd all be the monitoring VM's.
            scrape.graphite = {
              inherit (exporter) port;
              honorLabels = true;
            };

            server.grafana.dashboards.nas = nas;

            rules.nas = [
              {
                # The exporter forgets a series 5 minutes after its last sample.
                alert = "NasReportingStopped";
                expr = "absent(netdata_truenas_cpu_usage)";
                for = "10m";
                labels.severity = "warning";
                annotations.summary = "The NAS stopped sending its metrics (TrueNAS: Reporting → Exporters)";
              }
              {
                alert = "NasCpuHot";
                expr = ''netdata_cputemp{dimension="cpu"} > 85'';
                for = "10m";
                labels.severity = "warning";
                annotations.summary = "The NAS' CPU is at {{ $value }} °C";
              }
            ];
          };
        };
      };
  };
}
