{ self, ... }:
let
  mountPoint = "/backups";
  # node_exporter's textfile collector: each pull leaves its last success here.
  metricsDir = "/run/backup-metrics";
in
{
  flake = {
    # Pulls the state other machines declare (backup-source) every night, each host into its own NAS dataset (backups/<host>).
    # Only those datasets are mounted here; TrueNAS snapshots them, so the history lives where neither this VM nor the machines it pulls from can reach it.
    # Hosts only: the microVMs' state is on the NAS already (NVMe-oF).
    nixosModules.service-backup =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        # The hosts that declare state, by name, with their inventory entry; pulled over the tailnet if it has a pinned address there, else over the LAN.
        sources =
          lib.mapAttrs
            (
              name: _:
              {
                address = self.inventory.${name}.tailnetIp or self.inventory.${name}.ip;
              }
              // self.inventory.${name}
            )
            (lib.filterAttrs (_: host: host.config.backup-source.paths or { } != { }) self.nixosConfigurations);

        knownHosts = pkgs.writeText "backup-known-hosts" (
          lib.concatMapAttrsStringSep "\n" (_: source: "${source.address} ${source.sshHostKey}") sources
        );

        ssh = lib.concatStringsSep " " [
          (lib.getExe pkgs.openssh)
          "-i ${(lib.head config.services.openssh.hostKeys).path}"
          "-o BatchMode=yes"
          "-o StrictHostKeyChecking=yes"
          "-o UserKnownHostsFile=${knownHosts}"
        ];
      in
      {
        imports = [ self.nixosModules.tailnet-client ];

        # In the tailnet only to reach the vps (tag:backup, see the headscale policy in vpn-server.nix).
        # Its root is wiped on every restart, so it joins anew each boot with an ephemeral key; headscale drops the old node.
        services.tailscale = {
          authKeyFile = config.sops.secrets."tailnet/authKey".path;
          extraSetFlags = [ "--accept-dns=false" ];
        };

        # The exports map root to root: rsync keeps every file's owner, which Dovecot needs after a restore.
        shared-volumes.mounts = lib.mapAttrs' (
          name: _:
          lib.nameValuePair "${mountPoint}/${name}" {
            volume = "backups";
            subPath = name;
            services = [ "backup-pull-${name}" ];
          }
        ) sources;

        systemd.services = lib.mapAttrs' (
          name: source:
          lib.nameValuePair "backup-pull-${name}" {
            description = "Pull ${name}'s state into the backups dataset";
            wants = [ "network-online.target" ];
            after = [
              "network-online.target"
              "tailscaled.service"
            ];
            startAt = "*-*-* 03:00:00";
            path = [
              pkgs.rsync
              pkgs.gawk
            ];
            serviceConfig.Type = "oneshot";
            # A mail deleted there is deleted here too: older versions are in the dataset's snapshots.
            # Its statistics (--stats, plain numbers) end up in the journal and as metrics (the Backups dashboard).
            script = ''
              start=$(date +%s)
              stats=$(rsync --archive --hard-links --numeric-ids --delete --stats --no-human-readable \
                --rsh=${lib.escapeShellArg ssh} backup-pull@${source.address}:/ ${mountPoint}/${name}/)
              end=$(date +%s)
              printf '%s\n' "$stats"

              {
                echo "backup_last_success_timestamp_seconds{source=\"${name}\"} $end"
                echo "backup_duration_seconds{source=\"${name}\"} $((end - start))"
                printf '%s\n' "$stats" | awk -F': ' '
                  function metric(name, value) { split(value, number, " "); printf "backup_%s{source=\"${name}\"} %s\n", name, number[1] }
                  $1 == "Number of files"                     { metric("files", $2) }
                  $1 == "Number of created files"             { metric("created_files", $2) }
                  $1 == "Number of deleted files"             { metric("deleted_files", $2) }
                  $1 == "Number of regular files transferred" { metric("transferred_files", $2) }
                  $1 == "Total file size"                     { metric("size_bytes", $2) }
                  $1 == "Total bytes received"                { metric("received_bytes", $2) }
                '
              } > ${metricsDir}/${name}.prom.tmp
              mv ${metricsDir}/${name}.prom.tmp ${metricsDir}/${name}.prom
            '';
          }
        ) sources;

        systemd.tmpfiles.settings.backup-metrics.${metricsDir}.d.mode = "0755";
        services.prometheus.exporters.node.extraFlags = [ "--collector.textfile.directory=${metricsDir}" ];

        monitoring.rules.backup = [
          {
            alert = "BackupTooOld";
            # Over a week, so a restart of this VM (which loses the files above) doesn't forget the last success.
            expr = "time() - max by (source) (max_over_time(backup_last_success_timestamp_seconds[7d])) > 36 * 3600";
            labels.severity = "warning";
            annotations.summary = "{{ $labels.source }}: the last backup is {{ $value | humanizeDuration }} old";
          }
        ];

        # One line per source. The figures are each night's pull; the history of the data itself is in the snapshots.
        monitoring.builtDashboards.backups =
          let
            inherit (self.lib.grafana) dashboard timeseries;
            at = x: y: {
              inherit x y;
              w = 12;
              h = 8;
            };
            perSource = metric: [
              {
                expr = "max by (source) (${metric})";
                legend = "{{source}}";
              }
            ];
          in
          dashboard {
            uid = "backups";
            title = "Backups";
            from = "now-30d";
            panels = [
              (timeseries "Since the last backup" (at 0 0) "s" (
                perSource "time() - max_over_time(backup_last_success_timestamp_seconds[7d])"
              ))
              (timeseries "Size" (at 12 0) "bytes" (perSource "backup_size_bytes"))
              (timeseries "Files" (at 0 8) "short" (perSource "backup_files"))
              (timeseries "Files changed per backup" (at 12 8) "short" [
                {
                  expr = "max by (source) (backup_created_files)";
                  legend = "{{source}} new";
                }
                {
                  expr = "max by (source) (backup_transferred_files)";
                  legend = "{{source}} copied (new or changed)";
                }
                {
                  expr = "max by (source) (backup_deleted_files)";
                  legend = "{{source}} deleted";
                }
              ])
              (timeseries "Transferred over the tailnet" (at 0 16) "bytes" (perSource "backup_received_bytes"))
              (timeseries "Duration" (at 12 16) "s" (perSource "backup_duration_seconds"))
            ];
          };
      };

    nixosModules.backup = self.lib.sandbox "backup" (
      { lib, ... }: {
        # Only while some machine declares state to pull.
        enable = lib.any (host: host.config.backup-source.paths or { } != { }) (
          lib.attrValues self.nixosConfigurations
        );
        secrets.entries."tailnet/authKey" = { };
        nixos = self.nixosModules.service-backup;
      }
    );
  };
}
