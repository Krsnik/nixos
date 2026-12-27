{ self, ... }: {
  flake = {
    nixosModules.mail-reports = self.lib.sandbox "mail-reports" ({
      topology.name = "DMARC Report Viewer";

      # Private (LAN and tailnet only), as on the NAS.
      expose.mail-reports.port = 8080;

      secrets.entries = {
        # reports@'s IMAP password (its hash is in the mail VM's secrets).
        imapPassword = { };
        # The web UI's basic auth (user `admin`), its only login.
        httpPassword = { };
      };

      nixos =
        {
          config,
          lib,
          pkgs,
          sandbox,
          ...
        }:
        let
          web = sandbox.expose.mail-reports;
        in
        {
          sops = {
            templates.mail-reports = {
              content = ''
                IMAP_PASSWORD=${config.sops.placeholder.imapPassword}
                HTTP_SERVER_PASSWORD=${config.sops.placeholder.httpPassword}
              '';
              restartUnits = [ "mail-reports.service" ];
            };
          };

          systemd.network.wait-online = {
            enable = true;
            anyInterface = true;
          };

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
              IMAP_HOST = (self.lib.configOf "mail").mailserver.fqdn;
              IMAP_USER = "reports@${web.domain}";
              HTTP_SERVER_BINDING = "0.0.0.0";
              HTTP_SERVER_PORT = toString web.port;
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
    });
  };
}
