{ self, ... }: {
  flake = {
    # A dead man's switch for the monitoring server, on a machine elsewhere (the vps):
    # Alertmanager calls it every minute (the always-firing Watchdog, alerting.watchdogUrlFile), and when the calls stop, this machine mails.
    # The mailserver is at home too: while all of home is down, that mail waits in the relay's queue, so it only tells afterwards.
    # So a monitoring server that can't alert any more (it, its host, the NAS, home's internet or power is down) is noticed.
    # Off the critical path: nginx answers, a timer checks; neither touches the mail it relays.
    nixosModules.monitoring-dead-mans-switch =
      { config, lib, ... }:
      let
        cfg = config.monitoring.deadMansSwitch;
        alerting = (self.lib.configOf "monitoring").monitoring.server.alerting;

        # Each call leaves a line here; every check empties it, so it's non-empty exactly when a call came since the last one.
        # A signal, not a record: in nginx's runtime directory (tmpfs, emptied when nginx restarts: one silent check at most).
        log = "/run/nginx/watchdog.log";
        checkEvery = 5; # minutes
        silentChecks = 2; # in a row before the mail: 10 minutes without a call

        # Like the alert mails (monitoring-alertmanager), as if it were one: the same headers, so they thread and sieve alike.
        alertname = "MonitoringSilent";
        thread = "<alert.${alertname}.${config.networking.hostName}@alertmanager>";
        mail = status: body: ''
          ${config.security.wrapperDir}/sendmail -t <<EOF
          From: Dead man's switch <${cfg.from}>
          To: ${cfg.to}
          Subject: [CRITICAL] [${lib.toUpper status}] ${alertname} (${config.networking.hostName})
          X-Alert-Severity: critical
          X-Alert-Status: ${status}
          References: ${thread}
          In-Reply-To: ${thread}

          ${body}
          EOF
        '';
      in
      {
        key = "monitoring-dead-mans-switch";

        imports = [
          self.nixosModules.monitored
          self.nixosModules.impermanent-root
        ];

        options.monitoring.deadMansSwitch = {
          port = lib.mkOption {
            type = lib.types.port;
            default = 9095;
            description = "The port Alertmanager calls (/watchdog), open to the monitoring server only.";
          };
          from = lib.mkOption {
            type = lib.types.str;
            default = alerting.email.from;
            defaultText = "the monitoring server's alert sender";
            description = "The sender of its mails.";
          };
          to = lib.mkOption {
            type = lib.types.str;
            default = alerting.email.to;
            defaultText = "the monitoring server's alert recipient";
            description = "Who it mails.";
          };
        };

        config = {
          # Whether it alerted already, so a silent home isn't mailed about after every reboot.
          impermanent-root.directories = [ "/var/lib/dead-mans-switch" ];

          # On every address, not just the tailnet's: nginx would fail to start before tailscale0 is up, and take the mail's web parts with it.
          services.nginx.virtualHosts.dead-mans-switch = {
            listen = [
              {
                addr = "0.0.0.0";
                inherit (cfg) port;
              }
            ];
            extraConfig = "access_log off;";
            locations."= /watchdog".extraConfig = ''
              access_log ${log};
              return 204;
            '';
            locations."/".return = "404";
          };
          networking.firewall.allowedTCPPortsFrom.${config.monitoring.serverAddress} = [ cfg.port ];

          systemd.services.dead-mans-switch = {
            description = "Mail when the monitoring server's Watchdog stops calling";
            startAt = "*:0/${toString checkEvery}";
            serviceConfig = {
              Type = "oneshot";
              StateDirectory = "dead-mans-switch";
            };
            script = ''
              silent=$STATE_DIRECTORY/silent
              alerted=$STATE_DIRECTORY/alerted

              if [ -s ${log} ]; then
                : > ${log}
                echo 0 > "$silent"
              else
                echo $(( $(cat "$silent" 2>/dev/null || echo 0) + 1 )) > "$silent"
              fi
              checks=$(cat "$silent")

              if [ "$checks" -ge ${toString silentChecks} ] && [ ! -e "$alerted" ]; then
                ${mail "firing" ''
                  No Watchdog call from the monitoring server for $((checks * ${toString checkEvery})) minutes, so it can't alert.
                  Down: the monitoring VM, the hypervisor, the NAS, home's internet or power, or the tailnet between home and ${config.networking.hostName}.
                ''}
                touch "$alerted"
              elif [ "$checks" -eq 0 ] && [ -e "$alerted" ]; then
                ${mail "resolved" ''
                  The monitoring server's Watchdog calls ${config.networking.hostName} again; its own alerts will tell what happened meanwhile.
                ''}
                rm "$alerted"
              fi
            '';
          };
        };
      };
  };
}
