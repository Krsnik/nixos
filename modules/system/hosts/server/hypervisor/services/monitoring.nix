{ inputs, self, ... }:
let
  subdomain = "monitoring";
  domain = "krsnik.at";
  public = false;

  dataDir = "/var/lib/monitoring";

  # Push notifications for the critical alerts, the one way to hear of the mailserver's own outage.
  ntfy = {
    domain = "ntfy.${domain}";
    port = 2586;
    topic = "alerts";
  };

  # Where each part keeps its state, as a directory of the one volume.
  stateDirs = {
    prometheus = {
      path = "/var/lib/prometheus2";
      user = "prometheus";
    };
    loki = {
      path = "/var/lib/loki";
      user = "loki";
    };
    grafana = {
      path = "/var/lib/grafana";
      user = "grafana";
    };
    # A DynamicUser: systemd hands the directory to whichever uid it picks.
    alertmanager = {
      path = "/var/lib/private/alertmanager";
      user = "root";
    };
    tailscaled = {
      path = "/var/lib/tailscale";
      user = "root";
    };
    # A DynamicUser too. Its cache keeps what the phone missed while it was offline.
    ntfy-sh = {
      path = "/var/lib/private/ntfy-sh";
      user = "root";
    };
  };

in
{
  flake = {
    nixosModules.service-monitoring = { config, pkgs, ... }: {
      topology.self.services.grafana.name = "Grafana";

      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.monitoring-server
        self.nixosModules.service-monitoring-filesystem
        self.nixosModules.tailnet-client
      ];

      # In the tailnet only to reach the vps (tag:monitoring, see the headscale policy in vpn-server.nix).
      sops.secrets."tailnet/authKey" = { };
      services.tailscale = {
        authKeyFile = config.sops.secrets."tailnet/authKey".path;
        # Keep resolving through blocky (DHCP): the internet probes and everything else rely on it.
        extraSetFlags = [ "--accept-dns=false" ];
      };

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/monitoring.sops.yaml";
        secrets = {
          # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
          "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
          "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          "grafana/secret_key".owner = config.users.users.grafana.name;
          "grafana/admin_password".owner = config.users.users.grafana.name;
          # Read as a systemd credential, by root.
          "truenas/apiKey" = { };
          # The plain password of alerts@krsnik.at, read by Alertmanager as a systemd credential.
          "alerting/smtpPassword" = { };
          # From `just new-ntfy-users`.
          "ntfy/phonePasswordHash" = { };
          "ntfy/alertmanagerPasswordHash" = { };
          "ntfy/alertmanagerToken" = { };
        };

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

      services.ntfy-sh = {
        enable = true;
        settings = {
          base-url = "https://${ntfy.domain}";
          listen-http = ":${toString ntfy.port}";
          behind-proxy = true;
          # Nobody without an account; the phone reads, Alertmanager writes, both the one topic.
          auth-default-access = "deny-all";
          auth-access = [
            "phone:${ntfy.topic}:ro"
            "alertmanager:${ntfy.topic}:wo"
          ];
          # A phone off for a weekend still gets what it missed.
          cache-duration = "72h";
        };
        environmentFile = config.sops.templates."ntfy.env".path;
      };
      # Only through the reverse proxy (homebase); Alertmanager comes from this VM itself.
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ ntfy.port ];

      monitoring.server = {
        internet.resolvers.blocky = "${self.inventory.homebase.ip}:53";

        truenas = {
          url = "wss://nas.${domain}/api/current";
          apiKeyFile = config.sops.secrets."truenas/apiKey".path;
        };

        # The vps mails when this stops calling (monitoring-dead-mans-switch). Not a secret: only this VM may call it.
        alerting.watchdogUrlFile = toString (
          pkgs.writeText "watchdog-url" "http://${self.inventory.vps.tailnetIp}:${toString (self.lib.configOf "vps").monitoring.deadMansSwitch.port}/watchdog"
        );

        # Critical alerts are pushed too: email can't report the mailserver's own outage.
        alerting.ntfy = {
          # Straight to ntfy on this VM, not through the reverse proxy: the alerts don't depend on homebase.
          url = "http://127.0.0.1:${toString ntfy.port}";
          inherit (ntfy) topic;
          configFile = config.sops.templates."alertmanager-ntfy.yml".path;
        };

        alerting.email = {
          from = "alerts@${domain}";
          to = "kristian@${domain}";
          smarthost = "mail.${domain}:465";
          passwordFile = config.sops.secrets."alerting/smtpPassword".path;
          # Grafana's list of the active alerts, with the Alertmanager data source (by name) selected.
          link = "https://${subdomain}.${domain}/alerting/groups?alertmanager=Alertmanager";
        };

        grafana = {
          domain = "${subdomain}.${domain}";
          proxyAddress = self.inventory.homebase.ip;
          secretKeyFile = config.sops.secrets."grafana/secret_key".path;
          # Signing in is through Keycloak; the built-in admin stays for the API (basic auth) if Keycloak is down.
          adminPasswordFile = config.sops.secrets."grafana/admin_password".path;
          oidc.issuer = "https://${(self.lib.configOf "keycloak").services.keycloak.settings.hostname}/realms/krsnik";
        };
      };
    };

    nixosModules.service-monitoring-filesystem = { config, lib, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:9d30e6a6-a9fd-453b-b619-bff117cf166c";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          monitoring = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:monitoring";

            mounts = {
              ${dataDir} = {
                device = "/dev/disk/by-uuid/93d6680b-0326-4eb7-8eaa-70a5cb9b3857";
                # Its tmpfiles rules (the bind mounts' sources below, with their owners) only run for the services named here.
                services = lib.attrNames stateDirs;
              };
            }
            // lib.mapAttrs' (
              name: dir:
              lib.nameValuePair dir.path {
                device = "${dataDir}/${name}";
                extraOptions = [ "bind" ];
                services = [ name ];
              }
            ) stateDirs;
          };
        };
      };

      # The bind mounts' sources, so an empty volume works.
      systemd.tmpfiles.settings.monitoring = lib.mapAttrs' (
        name: dir:
        lib.nameValuePair "${dataDir}/${name}" {
          d = {
            inherit (dir) user;
            group = config.users.users.${dir.user}.group;
            mode = "0700";
          };
        }
      ) stateDirs;
    };

    nixosModules.monitoring = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services = {
        monitoring = {
          vcpu = 2;
          memorySize = 2560;
          modules = [
            self.nixosModules.service-monitoring
          ];
        };
      };

      reverse-proxy.virtualHosts.${ntfy.domain}.locations."/" = {
        proxyPass = "http://${self.inventory.monitoring.ip}:${toString ntfy.port}";
        recommendedProxySettings = true;
        # The app keeps one connection open for instant delivery (ntfy's keepalive is 45 s).
        proxyWebsockets = true;
        extraConfig = ''
          proxy_buffering off;
          proxy_read_timeout 3m;
        '';
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        inherit public;
        topologyService = "grafana";

        locations."/" = {
          proxyPass = "http://${self.inventory.monitoring.ip}:${toString (self.lib.configOf "monitoring").services.grafana.settings.server.http_port}";
          recommendedProxySettings = true;
          proxyWebsockets = true;
        };
      };
    };
  };
}
