{ self, ... }: {
  flake = {
    # Probes from the outside (monitoring.probes of every machine), so the history of `probe_success` is each
    # service's uptime. This machine also probes the internet itself, to tell an outage at home from a broken service.
    nixosModules.monitoring-blackbox =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.monitoring.server.internet;

        # Sites whose internet probes stopped arriving (Prometheus drops a series 5 minutes after its last sample),
        # and sites whose public services still answer this machine's probes.
        # Together they tell a site that's offline from one that only can't report: a dead tailnet or push path.
        silent = ''
          (group by (instance) (max_over_time(probe_success{probe=~"internet-.*"}[1d]))
          unless group by (instance) (probe_success{probe=~"internet-.*"}))'';
        answering = ''(max by (instance) (probe_success{probe!~"internet-.*"}) == 1)'';

        # IPv4 only, like the reverse proxy and the LAN DNS.
        ip4 = {
          preferred_ip_protocol = "ip4";
          ip_protocol_fallback = false;
        };
      in
      {
        key = "monitoring-blackbox";

        imports = [ self.nixosModules.monitored ];

        options.monitoring.server.internet = {
          urls = lib.mkOption {
            type = with lib.types; listOf str;
            # Explicitly without rate limits, unlike most public resolvers' ping targets.
            default = [ "https://api.ipify.org" ];
            description = "HTTPS URLs on the internet to fetch; the internet is down when none answers.";
          };

          resolvers = lib.mkOption {
            type = with lib.types; attrsOf str;
            default = { };
            example.blocky = "10.0.0.100:53";
            description = "DNS resolvers to check (host:port), by name; each must resolve a name on the internet.";
          };
        };

        config = {
          services.prometheus.exporters.blackbox = {
            enable = true;
            listenAddress = "127.0.0.1";
            configFile = pkgs.writeText "blackbox.json" (
              builtins.toJSON {
                modules = {
                  # Up means it answers at all, over valid TLS: a login page (401, 403) or a redirect is up, a 5xx
                  # (e.g. the reverse proxy's 502 for a stopped VM) is down.
                  https = {
                    prober = "http";
                    timeout = "10s";
                    http = ip4 // {
                      fail_if_not_ssl = true;
                      follow_redirects = false;
                      valid_status_codes = lib.range 200 499;
                    };
                  };
                  icmp = {
                    prober = "icmp";
                    timeout = "5s";
                    icmp = ip4;
                  };
                  dns = {
                    prober = "dns";
                    timeout = "5s";
                    dns = ip4 // {
                      query_name = "nixos.org";
                      query_type = "A";
                      valid_rcodes = [ "NOERROR" ];
                    };
                  };
                  tcp = {
                    prober = "tcp";
                    timeout = "10s";
                    tcp = ip4;
                  };
                  tcp_tls = {
                    prober = "tcp";
                    timeout = "10s";
                    tcp = ip4 // {
                      tls = true;
                    };
                  };
                };
              }
            );
          };

          # Prometheus reaches it locally (probeConfigs); it isn't scraped itself, a stopped exporter fails every probe job.
          monitoring = {
            probes =
              lib.listToAttrs (
                map (
                  url:
                  lib.nameValuePair "internet-${lib.removePrefix "https://" url}" {
                    module = "https";
                    target = url;
                  }
                ) cfg.urls
              )
              // lib.mapAttrs' (
                name: resolver:
                lib.nameValuePair "dns-${name}" {
                  module = "dns";
                  target = resolver;
                }
              ) cfg.resolvers;

            rules.probes = [
              # Per site: `instance` is this machine (home) or a machine at another site probing its own internet (monitoring.internetProbe),
              # whose results arrive late or not at all while it's cut off.
              {
                alert = "InternetDown";
                expr = ''max by (instance) (probe_success{probe=~"internet-.*"}) == 0'';
                for = "2m";
                labels.severity = "critical";
                annotations.summary = "{{ $labels.instance }}: no host on the internet answers";
              }
              {
                alert = "SiteUnreachable";
                # Which of the two, the site's buffered probes tell once it's back.
                expr = "${silent} unless on (instance) ${answering}";
                for = "1m";
                labels.severity = "critical";
                annotations.summary = "{{ $labels.instance }}: its internet probes stopped arriving and its public services don't answer; it or its internet is down";
              }
              {
                alert = "SiteNotReporting";
                expr = "${silent} and on (instance) ${answering}";
                for = "1m";
                labels.severity = "warning";
                annotations.summary = "{{ $labels.instance }}: its internet probes stopped arriving, but its public services answer; the tailnet or the push to the monitoring is broken";
              }
              {
                alert = "ProbeFailed";
                # The internet probes have their own alert; the others mean a service is down.
                expr = ''probe_success{probe!~"internet-.*"} == 0'';
                for = "5m";
                labels.severity = "critical";
                annotations.summary = "{{ $labels.probe }} is down ({{ $labels.target }})";
              }
              {
                alert = "CertificateExpiresSoon";
                expr = "probe_ssl_earliest_cert_expiry - time() < 14 * 86400";
                for = "1h";
                labels.severity = "warning";
                annotations.summary = "{{ $labels.probe }}: the certificate expires in {{ $value | humanizeDuration }}";
              }
            ];
          };
        };
      };
  };
}
