{ self, ... }: {
  flake = {
    # Sends the alerts of Prometheus and Loki by email and the critical ones as push notifications (ntfy) too, and the always-firing
    # Watchdog to an outside dead man's switch. Each channel is optional.
    nixosModules.monitoring-alertmanager =
      { config, lib, ... }:
      let
        cfg = config.monitoring.server.alerting;
        alertmanager = config.services.prometheus.alertmanager;
        ntfy = config.services.prometheus.alertmanager-ntfy;

        # Alertmanager runs as a DynamicUser: secrets reach it as systemd credentials.
        credentials = lib.filterAttrs (_: file: file != null) {
          smtp-password = if cfg.email == null then null else cfg.email.passwordFile;
          watchdog-url = cfg.watchdogUrlFile;
        };
        credential = name: "/run/credentials/alertmanager.service/${name}";

        # A Message-ID-shaped name for an alert group from its labels (route.group_by), e.g. <alert.TargetDown.nas@alertmanager>.
        alertThread = ''<alert.{{ reReplaceAll "[^A-Za-z0-9.]+" "-" (join "." .GroupLabels.Values) }}@alertmanager>'';

        emailReceiver = lib.optionalAttrs (cfg.email != null) {
          email_configs = [
            {
              inherit (cfg.email) to from smarthost;
              auth_username = cfg.email.from;
              auth_password_file = credential "smtp-password";
              send_resolved = true;
              # A short body of our own: the default one links to Alertmanager's own UI and Prometheus, which aren't reachable from outside the VM.
              html = ''
                {{ range .Alerts }}
                <p><b>{{ .Status | toUpper }}</b> {{ .Labels.alertname }}{{ with .Labels.instance }} on {{ . }}{{ end }}<br>
                {{ .Annotations.summary }}<br>
                <small>since {{ .StartsAt.Local.Format "2006-01-02 15:04" }}{{ if eq .Status "resolved" }}, resolved {{ .EndsAt.Local.Format "2006-01-02 15:04" }}{{ end }}</small></p>
                {{ end }}
                ${lib.optionalString (
                  cfg.email.link != null
                ) ''<p><a href="${cfg.email.link}">Open in Grafana</a></p>''}
              '';
              # The severity, for the reader and for mail filters (sieve)
              headers = {
                Subject = ''[{{ .CommonLabels.severity | toUpper }}] {{ template "email.default.subject" . }}'';
                X-Alert-Severity = "{{ .CommonLabels.severity }}";
                X-Alert-Status = "{{ .Status }}";
                # Mail can't be changed once sent, so each alert's mails share one thread instead: all point
                # at the same made-up parent, derived from the group (one rule on one instance). The
                # conversation's newest mail then shows whether it's still firing.
                References = alertThread;
                In-Reply-To = alertThread;
              };
            }
          ];
        };

        pushReceiver = lib.optionalAttrs ntfy.enable {
          webhook_configs = [
            {
              url = "http://${ntfy.settings.http.addr}/hook";
              send_resolved = true;
            }
          ];
        };
      in
      {
        key = "monitoring-alertmanager";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.alerting = {
          email = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  to = lib.mkOption {
                    type = lib.types.str;
                    description = "Where alerts go.";
                  };
                  from = lib.mkOption {
                    type = lib.types.str;
                    description = "The sender, also the SMTP login.";
                  };
                  smarthost = lib.mkOption {
                    type = lib.types.str;
                    example = "mail.example.com:465";
                    description = "The SMTP server (host:port); port 465 is implicit TLS.";
                  };
                  passwordFile = lib.mkOption {
                    type = lib.types.str;
                    description = "File with the SMTP password.";
                  };
                  link = lib.mkOption {
                    type = with lib.types; nullOr str;
                    default = null;
                    example = "https://grafana.example.com/alerting/groups?alertmanager=Alertmanager";
                    description = "A page each mail links to, e.g. the alert list in Grafana; no link without it.";
                  };
                };
              }
            );
            default = null;
            description = "Alerts by email.";
          };

          ntfy = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  url = lib.mkOption {
                    type = lib.types.str;
                    example = "https://ntfy.example.com";
                    description = "The ntfy server.";
                  };
                  topic = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    description = "The topic to publish to; on ntfy.sh, where the topic is the password, leave it empty and set it in `configFile`.";
                  };
                  configFile = lib.mkOption {
                    type = with lib.types; nullOr str;
                    default = null;
                    example = "/run/secrets/alertmanager-ntfy.yml";
                    description = "alertmanager-ntfy config with the secret part, merged over the rest: e.g. `ntfy.auth.token`.";
                  };
                };
              }
            );
            default = null;
            description = "Critical alerts as push notifications too.";
          };

          watchdogUrlFile = lib.mkOption {
            type = with lib.types; nullOr str;
            default = null;
            description = "File with the URL of a dead man's switch (e.g. a healthchecks.io check) the Watchdog alert keeps calling.";
          };
        };

        config = {
          services.prometheus.alertmanager = {
            enable = true;
            configuration = {
              route = {
                receiver = "notify";
                group_by = [
                  "alertname"
                  "instance"
                ];
                group_wait = "30s";
                group_interval = "5m";
                repeat_interval = "12h";
                routes = [
                  {
                    matchers = [ ''alertname="Watchdog"'' ];
                    receiver = "watchdog";
                    group_wait = "0s";
                    group_interval = "1m";
                    repeat_interval = "1m";
                  }
                  {
                    matchers = [ ''severity="critical"'' ];
                    receiver = "notify-critical";
                  }
                ];
              };

              # A service behind a dead internet connection is no news. Home's (this machine's probes) cuts the monitoring off from everything outside; another site's only from that site.
              inhibit_rules = [
                {
                  source_matchers = [
                    ''alertname="InternetDown"''
                    ''instance="${config.networking.hostName}"''
                  ];
                  target_matchers = [
                    ''alertname=~"ProbeFailed|CertificateExpiresSoon|SiteUnreachable|SiteNotReporting"''
                  ];
                }
                {
                  source_matchers = [ ''alertname=~"InternetDown|SiteUnreachable"'' ];
                  target_matchers = [ ''alertname=~"ProbeFailed|CertificateExpiresSoon|TargetDown"'' ];
                  equal = [ "instance" ];
                }
                # A site that can't report can't be scraped over the same path either; its services answer, so a failed
                # probe of one of them is still news.
                {
                  source_matchers = [ ''alertname="SiteNotReporting"'' ];
                  target_matchers = [ ''alertname="TargetDown"'' ];
                  equal = [ "instance" ];
                }
              ];

              receivers = [
                ({ name = "notify"; } // emailReceiver)
                # Pushed too: the alerts that can't wait, and the way to hear of the mailserver's own outage, whose mail can't go out.
                ({ name = "notify-critical"; } // emailReceiver // pushReceiver)
                (
                  {
                    name = "watchdog";
                  }
                  // lib.optionalAttrs (cfg.watchdogUrlFile != null) {
                    webhook_configs = [
                      {
                        url_file = credential "watchdog-url";
                        send_resolved = false;
                      }
                    ];
                  }
                )
              ];
            };
          };

          systemd.services.alertmanager.serviceConfig.LoadCredential = lib.mapAttrsToList (
            name: file: "${name}:${file}"
          ) credentials;

          services.prometheus.alertmanager-ntfy = lib.mkIf (cfg.ntfy != null) {
            enable = true;
            settings.ntfy = {
              baseurl = cfg.ntfy.url;
              notification.topic = cfg.ntfy.topic;
            };
            extraConfigFiles = lib.optional (cfg.ntfy.configFile != null) cfg.ntfy.configFile;
          };

          monitoring.scrape.alertmanager.port = alertmanager.port;
        };
      };
  };
}
