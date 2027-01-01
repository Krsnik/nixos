{ self, ... }:
{
  flake = {
    nixosModules.monitoring = self.lib.sandbox "monitoring" (
      { guest, ... }: {
        topology = {
          service = "grafana";
          name = "Grafana";
        };

        vm = {
          vcpu = 2;
          memorySize = 1792;
          memoryPriority = "high";
        };

        expose = {
          monitoring = {
            port = guest.services.grafana.settings.server.http_port;
            websockets = true;
            # monitoring.server.grafana.proxyAddress opens it.
            firewall = false;
          };

          # Push notifications for the critical alerts, the one way to hear of the mailserver's own outage.
          # That home itself is down comes from the ntfy on the vps (monitoring-dead-mans-switch).
          ntfy = {
            subdomain = "home.ntfy";
            port = 2586;
            public = true;
            topologyService = "ntfy";
            # The app keeps one connection open for instant delivery (ntfy's keepalive is 45 s).
            websockets = true;
            vhost.locations."/".extraConfig = ''
              proxy_buffering off;
              proxy_read_timeout 3m;
            '';
          };
        };

        # Each part keeps its state in a directory of the one volume, bound to where it expects it.
        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:9d30e6a6-a9fd-453b-b619-bff117cf166c";
        persist.volume = {
          uuid = "93d6680b-0326-4eb7-8eaa-70a5cb9b3857";
          mountPoint = "/var/lib/monitoring";
          directories = {
            prometheus = {
              user = "prometheus";
              bindTo = "/var/lib/prometheus2";
              services = [ "prometheus" ];
            };
            loki = {
              user = "loki";
              bindTo = "/var/lib/loki";
              services = [ "loki" ];
            };
            grafana = {
              user = "grafana";
              bindTo = "/var/lib/grafana";
              services = [ "grafana" ];
            };
            # A DynamicUser: systemd hands the directory to whichever uid it picks.
            alertmanager = {
              user = "root";
              bindTo = "/var/lib/private/alertmanager";
              services = [ "alertmanager" ];
            };
            tailscaled = {
              user = "root";
              bindTo = "/var/lib/tailscale";
              services = [ "tailscaled" ];
            };
            # A DynamicUser too. Its cache keeps what the phone missed while it was offline.
            ntfy-sh = {
              user = "root";
              bindTo = "/var/lib/private/ntfy-sh";
              services = [ "ntfy-sh" ];
            };
          };
        };

        secrets.entries = {
          # services.tailscale's auth key, below.
          "tailnet/authKey" = { };
          "grafana/secret_key" = {
            owner = guest.users.users.grafana.name;
            random = true;
          };
          "grafana/admin_password".owner = guest.users.users.grafana.name;
          # Read as a systemd credential, by root.
          "truenas/apiKey" = { };
          # Typed into the switch's web interface once (docs/services/power-meter.md).
          "power-meter/token" = {
            random = true;
            restartUnits = [ "prometheus-json-exporter.service" ];
          };
          # The plain password of alerts@krsnik.at, read by Alertmanager as a systemd credential.
          "alerting/smtpPassword" = { };
          # From `just new-ntfy-users`.
          "ntfy/phonePasswordHash" = { };
          "ntfy/alertmanagerPasswordHash" = { };
          "ntfy/alertmanagerToken" = { };
        };

        nixos =
          {
            config,
            pkgs,
            sandbox,
            ...
          }:
          let
            web = sandbox.expose.monitoring;
            ntfy = sandbox.expose.ntfy;
            topic = "alerts";
          in
          {

            imports = [
              self.nixosModules.monitoring-server
              self.nixosModules.tailnet-client
            ];

            # In the tailnet only to reach the vps (tag:monitoring, see the headscale policy in vpn-server.nix).
            services.tailscale = {
              authKeyFile = config.sops.secrets."tailnet/authKey".path;
              # Keep resolving through blocky (DHCP): the internet probes and everything else rely on it.
              extraSetFlags = [ "--accept-dns=false" ];
            };

            sops = {
              # Both read by systemd (EnvironmentFile, LoadCredential), as root.
              templates = {
                "ntfy.env" = {
                  content = ''
                    NTFY_AUTH_USERS=phone:${config.sops.placeholder."ntfy/phonePasswordHash"}:user,alertmanager:${
                      config.sops.placeholder."ntfy/alertmanagerPasswordHash"
                    }:user
                    NTFY_AUTH_TOKENS=alertmanager:${config.sops.placeholder."ntfy/alertmanagerToken"}:alertmanager
                  '';
                  restartUnits = [ "ntfy-sh.service" ];
                };
                # Alertmanager's token, the secret part of its ntfy config.
                "alertmanager-ntfy.yml" = {
                  content = builtins.toJSON { ntfy.auth.token = config.sops.placeholder."ntfy/alertmanagerToken"; };
                  restartUnits = [ "alertmanager-ntfy.service" ];
                };
              };
            };

            # The alert mails don't need homebase's DNS either.
            networking.hosts.${self.inventory.mail.ip} = [ (self.lib.configOf "mail").mailserver.fqdn ];

            services.ntfy-sh = {
              enable = true;
              settings = {
                base-url = "https://${ntfy.fqdn}";
                listen-http = ":${toString ntfy.port}";
                behind-proxy = true;
                # Nobody without an account; the phone reads, Alertmanager writes, both the one topic.
                auth-default-access = "deny-all";
                auth-access = [
                  "phone:${topic}:ro"
                  "alertmanager:${topic}:wo"
                ];
                # A phone off for a weekend still gets what it missed.
                cache-duration = "72h";
              };
              environmentFile = config.sops.templates."ntfy.env".path;
            };

            monitoring.server = {
              # Of the volume's 98 GiB, shared with Loki and Grafana.
              retention.metricsSize = "70GB";

              internet.resolvers.blocky = "${self.inventory.homebase.ip}:53";

              powerMeter = {
                address = self.inventory.power-meter.ip;
                tokenFile = config.sops.secrets."power-meter/token".path;
              };

              truenas = {
                url = "wss://nas.${web.domain}/api/current";
                apiKeyFile = config.sops.secrets."truenas/apiKey".path;
              };

              # The vps pushes and mails when this stops calling (monitoring-dead-mans-switch). Not a secret: only this VM may call it.
              alerting.watchdogUrlFile = toString (
                pkgs.writeText "watchdog-url" "http://${self.inventory.vps.tailnetIp}:${toString (self.lib.configOf "vps").monitoring.deadMansSwitch.port}/watchdog"
              );

              # Critical alerts are pushed too: email can't report the mailserver's own outage.
              alerting.ntfy = {
                # Straight to ntfy on this VM, not through the reverse proxy: the alerts don't depend on homebase.
                url = "http://127.0.0.1:${toString ntfy.port}";
                inherit topic;
                configFile = config.sops.templates."alertmanager-ntfy.yml".path;
              };

              alerting.email = {
                from = "alerts@${web.domain}";
                to = "kristian@${web.domain}";
                smarthost = "${(self.lib.configOf "mail").mailserver.fqdn}:465";
                passwordFile = config.sops.secrets."alerting/smtpPassword".path;
                # Grafana's list of the active alerts, with the Alertmanager data source (by name) selected.
                link = "https://${web.fqdn}/alerting/groups?alertmanager=Alertmanager";
              };

              grafana = {
                domain = web.fqdn;
                proxyAddress = self.inventory.homebase.ip;
                secretKeyFile = config.sops.secrets."grafana/secret_key".path;
                # Signing in is through Keycloak; the built-in admin stays for the API (basic auth) if Keycloak is down.
                adminPasswordFile = config.sops.secrets."grafana/admin_password".path;
                oidc.issuer = "https://${(self.lib.configOf "keycloak").services.keycloak.settings.hostname}/realms/krsnik";
              };
            };
          };
      }
    );
  };
}
