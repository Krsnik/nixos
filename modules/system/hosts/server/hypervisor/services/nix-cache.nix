{ inputs, self, ... }:
let
  subdomain = "nix-cache";
  domain = "krsnik.at";
  port = 8080;
  public = false;

  # Created by attic-bootstrap, see docs/nix-cache.md.
  cache = "main";

  # `nix key convert-secret-to-public < cache-key` of the `attic/cache-key` secret.
  cachePublicKey = "nix-cache.krsnik.at-1:EMccCp3x7ZFsKMbyScRXd+jo33iuqSlSyQkjdxMuDKg=";

  # Logs the attic client in with the token in the `token` credential.
  # Written with printf (a builtin) so the token never shows up in a process' arguments.
  atticLogin = endpoint: ''
    install -d -m 700 "$HOME/.config/attic"
    printf 'default-server = "local"\n[servers.local]\nendpoint = "${endpoint}"\ntoken = "%s"\n' \
      "$(< "$CREDENTIALS_DIRECTORY/token")" > "$HOME/.config/attic/config.toml"
  '';
in
{
  flake = {
    # Attic, in its own microvm. Whichever machine builds or fetches a path first pushes it (nix-cache-client).
    nixosModules.service-nix-cache =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        topology.self.services.attic.name = "Attic";

        imports = [
          self.nixosModules.firewall-from
          inputs.sops-nix.nixosModules.default
          self.nixosModules.service-nix-cache-filesystem
        ];

        sops = {
          useSystemdActivation = true;

          defaultSopsFile = self.lib.rootPath "secrets/services/attic.sops.yaml";
          secrets = {
            # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
            # Signs and verifies the tokens, see docs/nix-cache.md.
            "atticd/environment".restartUnits = [ "atticd.service" ];
            "attic/bootstrap-token".restartUnits = [ "attic-bootstrap.service" ];
            "attic/cache-key".restartUnits = [ "attic-bootstrap.service" ];
          };
        };

        users = {
          users.atticd = {
            isSystemUser = true;
            group = config.users.groups.atticd.name;
          };
          groups.atticd = { };
        };

        # The state dir is an NVMe-oF mount. DynamicUser would try to move it into /var/lib/private (EBUSY on a mountpoint).
        systemd.services.atticd.serviceConfig.DynamicUser = lib.mkForce false;

        services.atticd = {
          enable = true;

          environmentFile = config.sops.secrets."atticd/environment".path;

          # Storage stays at the module default under /var/lib/atticd.
          settings = {
            listen = "[::]:${toString port}";
            api-endpoint = "https://${subdomain}.${domain}/";
            # SQLite allows one writer at a time: concurrent pushes and narinfo lookups ran into pool timeouts (500s).
            # Peer authentication over the socket, as the atticd user.
            database.url = "postgresql:///atticd?host=/run/postgresql&user=${config.users.users.atticd.name}";

            # zstd's default level 8 is several times slower than 3, for slightly smaller NARs.
            compression = {
              type = "zstd";
              level = 3;
            };

            garbage-collection = {
              interval = "12 hours";
              # Roughly one NixOS release cycle; LRU, so paths still in use stay.
              default-retention-period = "6 months";
            };
          };
        };

        services.postgresql = {
          enable = true;
          dataDir = "/var/lib/postgresql";
          settings = {
            # attic commits every chunkref row on its own, and each commit waited for a WAL fsync over NVMe-oF: pushes
            # queued on WALWrite with the disk mostly idle. A crash loses at most the last few hundred ms of commits,
            # which only leaves chunk files nothing references (files are written before their rows).
            synchronous_commit = "off";
            # The chunk table and its indexes outgrew the default 128MB, so lookups read from disk.
            shared_buffers = "512MB";
          };
          ensureDatabases = [ "atticd" ];
          ensureUsers = [
            {
              name = config.users.users.atticd.name;
              ensureDBOwnership = true;
            }
          ];
        };

        systemd.tmpfiles.rules = [
          "d ${config.services.postgresql.dataDir} 0700 ${config.users.users.postgres.name} ${config.users.groups.postgres.name} - -"
        ];

        # Only for homebase's reverse proxy (firewall-from).
        networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

        # Creates the cache if it doesn't exist and gives it the signing key from sops, so a wiped volume comes back
        # with the same key. Attic has no API for setting a key, it only generates one on `cache create`, so the key is
        # written into its database directly (same format as `nix key generate-secret`).
        systemd.services.attic-bootstrap = {
          wantedBy = [ "multi-user.target" ];
          requires = [ "atticd.service" ];
          after = [ "atticd.service" ];

          path = [
            pkgs.attic-client
            pkgs.curl
            config.services.postgresql.package
          ];
          environment.HOME = "/run/attic-bootstrap";

          script = ''
            ${atticLogin "http://127.0.0.1:${toString port}"}

            # atticd doesn't signal readiness; any HTTP answer means it's listening.
            for _ in $(seq 30); do
              curl -s -o /dev/null http://127.0.0.1:${toString port}/ && break
              sleep 1
            done

            attic cache info local:${cache} > /dev/null 2>&1 || attic cache create --public local:${cache}

            # psql reads the key itself (backticks), so it never shows up in a process' arguments.
            psql -v ON_ERROR_STOP=1 atticd <<'EOF'
            \set key `cat "$CREDENTIALS_DIRECTORY/cache-key"`
            UPDATE cache SET keypair = btrim(:'key', E' \r\n') WHERE name = '${cache}';
            EOF

            # Fails if attic changed how it stores keys, instead of quietly signing with a key nobody trusts.
            # `cache info` prints to stderr.
            attic cache info local:${cache} 2>&1 | grep -qF '${cachePublicKey}'
          '';

          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # The database belongs to atticd.
            User = config.users.users.atticd.name;
            RuntimeDirectory = "attic-bootstrap";
            LoadCredential = [
              "token:${config.sops.secrets."attic/bootstrap-token".path}"
              "cache-key:${config.sops.secrets."attic/cache-key".path}"
            ];
            UMask = "0077";
          };
        };
      };

    nixosModules.service-nix-cache-filesystem = { config, ... }: {
      imports = [ self.nixosModules.nvme-of ];

      nvme-of = {
        enable = true;
        hostNqn = "nqn.2014-08.org.nvmexpress:uuid:ab802cbf-dbcb-4797-bd5e-58f46a2bdbc6";
        dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
        dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
        targets = {
          nix-cache = {
            address = self.inventory.nas.ip;
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:attic";

            mounts = {
              "/var/lib/atticd" = {
                device = "/dev/disk/by-uuid/1fa4ccbc-25b3-4550-977d-4a4e15fe9b83";
                services = [ "atticd" ];
              };
              ${config.services.postgresql.dataDir} = {
                device = "/var/lib/atticd/postgresql";
                extraOptions = [ "bind" ];
                services = [ "postgresql" ];
              };
            };
          };
        };
      };
    };

    nixosModules.nix-cache = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services = {
        attic = {
          # Compressing uploads is CPU-bound. On one vCPU concurrent pushes held their database connections until the
          # pool timed out (500s) and their buffered data got atticd OOM-killed. With zstd level 3, 2 are enough.
          vcpu = 2;
          memorySize = 2560;
          modules = [
            self.nixosModules.service-nix-cache
          ];
        };
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        inherit public;
        topologyService = "attic";

        locations."/" = {
          proxyPass = "http://${self.inventory.attic.ip}:${toString port}";
          recommendedProxySettings = true;
        };

        # Pushes upload whole NARs (GiBs for e.g. cef-binary): no size limit, stream them to attic instead of
        # buffering them here first (needs HTTP/1.1 for chunked uploads), and give attic time to chunk and compress
        # before it answers.
        extraConfig = ''
          client_max_body_size 0M;
          proxy_http_version 1.1;
          proxy_request_buffering off;
          proxy_read_timeout 10m;
          proxy_send_timeout 10m;
        '';
      };
    };

    # Every machine that uses the cache also fills it: whatever it builds or fetches is pushed, so the next machine
    # needing the same path gets it from the LAN.
    nixosModules.nix-cache-client = { config, pkgs, ... }: {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      # One token for every machine.
      sops.secrets."attic/push-token" = {
        sopsFile = self.lib.rootPath "secrets/shared/nix-cache.sops.yaml";
        restartUnits = [ "attic-watch-store.service" ];
      };

      nix.settings = {
        # Before cache.nixos.org (priority 40), so already built or fetched paths come from the LAN.
        substituters = [ "https://${subdomain}.${domain}/${cache}?priority=30" ];
        trusted-public-keys = [ cachePublicKey ];
        # Without internet, give up on cache.nixos.org quickly instead of hanging.
        connect-timeout = 3;
        # Build locally when a substitute can't be fetched.
        fallback = true;
        # Nix remembers a missing path for an hour by default. This cache fills while machines use it, so a path that
        # was missing a minute ago may well be there now; asking again over the LAN is cheap.
        narinfo-cache-negative-ttl = 60;
      };

      # A new Nix migrates the store database under an exclusive lock, the first time it runs as root: during a switch,
      # in the bootloader step. watch-store's daemon connection never closes, so that step would wait forever (Nix 2.35).
      # Pre-switch checks run before the bootloader step; the start-list makes switch-to-configuration start it again.
      # The checks run with systemd-run's PATH, which has no NixOS tools. Each check runs in its own subshell, so setting PATH here only affects this one.
      # Only a running watch-store holds the lock; on a host switching to its first config with the service, it isn't loaded and `stop` would fail.
      system.preSwitchChecks.attic-watch-store-release-store = ''
        PATH=${pkgs.coreutils}/bin:${config.systemd.package}/bin
        if systemctl is-active --quiet attic-watch-store.service && [ "$(readlink -f /run/current-system/sw/bin/nix)" != "$(readlink -f "$1/sw/bin/nix")" ]; then
          systemctl stop attic-watch-store.service
          mkdir -p /run/nixos
          echo attic-watch-store.service >> /run/nixos/start-list
        fi
      '';

      # Pushes every path that appears in the store, including the ones from cache.nixos.org, so deploys don't need
      # the internet. Paths already in the cache are skipped. Paths added while this isn't running or the cache isn't
      # reachable (e.g. a laptop away from home without the tailnet) are not pushed later.
      systemd.services.attic-watch-store = {
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];

        path = [
          pkgs.attic-client
          pkgs.curl
        ];
        environment.HOME = "/run/attic-watch-store";

        script = ''
          ${atticLogin "https://${subdomain}.${domain}"}

          # An unreachable cache (no DNS record yet, a laptop away from home) is no error: failing here would fail
          # every switch, and deploy-rs would roll back. Any HTTP answer means it's there.
          until curl -s -o /dev/null https://${subdomain}.${domain}/; do
            sleep 60
          done

          exec attic watch-store --ignore-upstream-cache-filter local:${cache}
        '';

        serviceConfig = {
          DynamicUser = true;
          RuntimeDirectory = "attic-watch-store";
          LoadCredential = "token:${config.sops.secrets."attic/push-token".path}";
          UMask = "0077";
          Restart = "on-failure";
          RestartSec = 10;
        };
      };
    };
  };
}
