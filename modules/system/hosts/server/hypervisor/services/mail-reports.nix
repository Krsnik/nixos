{ inputs, self, ... }:
let
  subdomain = "mail-reports";
  domain = "krsnik.at";
  port = 8080;
in
{
  flake = {
    nixosModules.service-mail-reports =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.sops-nix.nixosModules.default
          self.nixosModules.firewall-from
        ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/services/mail-reports.sops.yaml";
          secrets = {
            # reports@'s IMAP password (its hash is in the vps' secrets).
            imapPassword = { };
            # The web UI's basic auth (user `admin`), its only login.
            httpPassword = { };
          };

          templates.mail-reports = {
            content = ''
              IMAP_PASSWORD=${config.sops.placeholder.imapPassword}
              HTTP_SERVER_PASSWORD=${config.sops.placeholder.httpPassword}
            '';
            restartUnits = [ "mail-reports.service" ];
          };
        };

        topology.self.services.mail-reports.name = "DMARC Report Viewer";

        systemd.network.wait-online = {
          enable = true;
          anyInterface = true;
        };

        # Only homebase's reverse proxy (firewall-from).
        networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

        # Its fetches show in its journal (Loki), so no metrics are needed: each fetch from the reports@ mailbox ends in "Finished background update" (every 30 min) and reports "Detected <n> new mails".
        monitoring.logRules.mail-reports = [
          {
            # A failed fetch (e.g. a changed IMAP password) or a hung one logs no "Finished".
            alert = "DmarcViewerNotFetching";
            expr = ''absent_over_time({instance="mail-reports", unit="mail-reports.service"} |= "Finished background update" [2h])'';
            labels.severity = "warning";
            annotations.summary = "The DMARC report viewer hasn't read the reports@ mailbox for 2 hours";
          }
          {
            # Large providers send a report for every day you mailed them, several a day so far; a quiet week means the reports don't reach reports@ (DNS rua records, the mailserver) or the viewer doesn't see them.
            alert = "DmarcReportsStopped";
            expr = ''absent_over_time({instance="mail-reports", unit="mail-reports.service"} |~ "Detected [1-9][0-9]* new mails" [7d])'';
            labels.severity = "warning";
            annotations.summary = "No new DMARC report has arrived for a week";
          }
        ];

        systemd.services.mail-reports = {
          description = "DMARC and SMTP TLS report viewer";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];

          environment = {
            IMAP_HOST = "mail.${domain}";
            IMAP_USER = "reports@${domain}";
            HTTP_SERVER_BINDING = "0.0.0.0";
            HTTP_SERVER_PORT = toString port;
            HTTP_SERVER_USER = "admin";
            DNS_SERVER = "${self.inventory.homebase.ip}:53";
          };

          serviceConfig = {
            Type = "simple";
            DynamicUser = true;
            EnvironmentFile = config.sops.templates.mail-reports.path;
            ExecStart = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.dmarc-report-viewer;
            Restart = "on-failure";

            CapabilityBoundingSet = "";
            NoNewPrivileges = true;
            ProtectHome = true;
            ProtectSystem = "strict";
            ProtectClock = true;
            ProtectKernelLogs = true;
            PrivateTmp = true;
            PrivateDevices = true;
            PrivateUsers = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
            RestrictSUIDSGID = true;
            RemoveIPC = true;
            ProtectHostname = true;
            ProtectProc = "invisible";
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
            ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
          };
        };
      };

    nixosModules.mail-reports = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services.mail-reports = {
        modules = [ self.nixosModules.service-mail-reports ];
      };

      # Private (LAN and tailnet only), as on the NAS.
      reverse-proxy.virtualHosts."${subdomain}.${domain}".locations."/" = {
        proxyPass = "http://${self.inventory.mail-reports.ip}:${toString port}";
        recommendedProxySettings = true;
      };
    };
  };
}
