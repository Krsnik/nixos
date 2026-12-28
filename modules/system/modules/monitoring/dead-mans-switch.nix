{ inputs, self, ... }: {
  flake = {
    # A dead man's switch for the monitoring server, on a machine elsewhere (the vps):
    # Alertmanager calls it every minute (the always-firing Watchdog, alerting.watchdogUrlFile), and when the calls stop, this machine pushes to the phone, through an ntfy of its own:
    # the mailserver and the other ntfy are at home, so they are down as well. It mails too, for the record; that waits in the relay's queue until home is back.
    # So a monitoring server that can't alert any more (it, its host, the NAS, home's internet or power is down) is noticed.
    # Off the critical path: nginx answers, a timer checks; neither touches the mail it relays.
    nixosModules.monitoring-dead-mans-switch =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.deadMansSwitch;
        alerting = (self.lib.configOf "monitoring").monitoring.server.alerting;

        # Each call leaves a line here; every check empties it, so it's non-empty exactly when a call came since the last one.
        # A signal, not a record: in nginx's runtime directory (tmpfs, emptied when nginx restarts: one silent check at most).
        log = "/run/nginx/watchdog.log";
        checkEvery = 5; # minutes
        silentChecks = 2; # in a row before the mail: 10 minutes without a call

        ntfyPort = 2586;
        topic = "alerts"; # as on the ntfy at home
        sopsFile = self.lib.rootPath "secrets/hosts/${config.networking.hostName}.sops.yaml";
        push = title: body: ''
          ${lib.getExe pkgs.curl} --silent --show-error --fail --max-time 20 --output /dev/null \
            --header @${config.sops.templates."dead-mans-switch-ntfy".path} \
            --header ${lib.escapeShellArg "Title: ${title}"} --header "Priority: urgent" \
            --data ${lib.escapeShellArg body} http://127.0.0.1:${toString ntfyPort}/${topic}'';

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
          inputs.sops-nix.nixosModules.sops
          self.nixosModules.monitored
          self.nixosModules.impermanent-root
        ];

        options.monitoring.deadMansSwitch = {
          ntfyDomain = lib.mkOption {
            type = lib.types.str;
            example = "offsite.ntfy.example.com";
            description = "The name of this machine's own ntfy, public over https; the phone subscribes there besides the one at home.";
          };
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
          # Its secrets are from `just new-ntfy-users`.
          sops = {
            useSystemdActivation = true;
            secrets =
              lib.genAttrs
                [
                  "ntfy/phonePasswordHash"
                  "ntfy/publisherPasswordHash"
                  "ntfy/publisherToken"
                ]
                (_: {
                  inherit sopsFile;
                });
            templates = {
              "ntfy.env" = {
                content = ''
                  NTFY_AUTH_USERS=phone:${config.sops.placeholder."ntfy/phonePasswordHash"}:user,publisher:${
                    config.sops.placeholder."ntfy/publisherPasswordHash"
                  }:user
                  NTFY_AUTH_TOKENS=publisher:${config.sops.placeholder."ntfy/publisherToken"}:publisher
                '';
                restartUnits = [ "ntfy-sh.service" ];
              };
              "dead-mans-switch-ntfy".content = "Authorization: Bearer ${
                config.sops.placeholder."ntfy/publisherToken"
              }";
            };
          };

          # The same rules as the ntfy at home. Its messages (/var/lib/private) survive a reboot, for a phone that was offline.
          services.ntfy-sh = {
            enable = true;
            settings = {
              base-url = "https://${cfg.ntfyDomain}";
              listen-http = "127.0.0.1:${toString ntfyPort}";
              behind-proxy = true;
              auth-default-access = "deny-all";
              auth-access = [
                "phone:${topic}:ro"
                "publisher:${topic}:wo"
              ];
              cache-duration = "72h";
            };
            environmentFile = config.sops.templates."ntfy.env".path;
          };
          services.nginx.virtualHosts.${cfg.ntfyDomain} = {
            enableACME = true;
            forceSSL = true;
            locations."/" = {
              proxyPass = "http://127.0.0.1:${toString ntfyPort}";
              proxyWebsockets = true;
              recommendedProxySettings = true;
              extraConfig = ''
                proxy_buffering off;
                proxy_read_timeout 3m;
              '';
            };
          };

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
            description = "Push and mail when the monitoring server's Watchdog stops calling";
            startAt = "*:0/${toString checkEvery}";
            serviceConfig = {
              Type = "oneshot";
              StateDirectory = "dead-mans-switch";
            };
            script = ''
              silent=$STATE_DIRECTORY/silent
              pushed=$STATE_DIRECTORY/pushed
              mailed=$STATE_DIRECTORY/mailed

              if [ -s ${log} ]; then
                : > ${log}
                echo 0 > "$silent"
              else
                echo $(( $(cat "$silent" 2>/dev/null || echo 0) + 1 )) > "$silent"
              fi
              checks=$(cat "$silent")

              # The push is what reaches anyone while home is down: tried at every check until it works.
              if [ "$checks" -ge ${toString silentChecks} ]; then
                if [ ! -e "$pushed" ] && ${push "Home is silent" "No sign of life from the monitoring at home: it, the hypervisor, the NAS, or home's internet or power is down."}; then
                  touch "$pushed"
                fi
                if [ ! -e "$mailed" ]; then
                  ${mail "firing" ''
                    No Watchdog call from the monitoring server for $((checks * ${toString checkEvery})) minutes, so it can't alert.
                    Down: the monitoring VM, the hypervisor, the NAS, home's internet or power, or the tailnet between home and ${config.networking.hostName}.
                  ''}
                  touch "$mailed"
                fi
              elif [ "$checks" -eq 0 ]; then
                if [ -e "$pushed" ] && ${push "Home is back" "The monitoring at home calls again; its own alerts will tell what happened meanwhile."}; then
                  rm "$pushed"
                fi
                if [ -e "$mailed" ]; then
                  ${mail "resolved" ''
                    The monitoring server's Watchdog calls ${config.networking.hostName} again; its own alerts will tell what happened meanwhile.
                  ''}
                  rm "$mailed"
                fi
              fi
            '';
          };
        };
      };
  };
}
