{ inputs, self, ... }: {
  flake = {
    # https://freenet.org/nix/
    # One node for every device, with a port forwarded to it: the workstations' own ones fail behind other networks' NAT.
    # The input only seeds the binary: the node then updates itself in /var/lib/freenet/bin,
    # so the running version differs from the locked one.
    nixosModules.freenet = self.lib.sandbox "freenet" (
      { guest, ... }: {
        topology.name = "Freenet";

        vm = {
          vcpu = 2;
          # Below ~2.8 GiB the node skips checking contracts in an isolated process (--compile-isolation).
          memorySize = 3072;
          memoryPriority = "low";
        };

        # The dashboard, the apps and the API they use. Whoever gets past the login (oauth2-proxy below) controls the node,
        # its identities and keys, and the apps' files are served without one, so it stays private.
        expose.freenet = {
          port = 7509;
          websockets = true;
          # The apps keep a websocket open; nginx's default read timeout cuts it after 60s without traffic.
          vhost.locations."/".extraConfig = "proxy_read_timeout 1h;";
        };

        # UDP. Peers find it by address, so it needs no name of its own.
        forwarded.peer = {
          name = "@";
          port = 31337;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:1bc81124-a330-427c-aa84-ae7783a06b5c";
        persist.volume = {
          uuid = "dd65564f-0c5b-4002-824e-ad9dd478bf3e";
          mountPoint = guest.users.users.freenet.home;
          services = [ "freenet-node" ];
        };

        nixos =
          {
            lib,
            pkgs,
            sandbox,
            ...
          }:
          let
            dashboard = sandbox.expose.freenet;
            inherit (sandbox.forwarded) peer;

            inherit (inputs.freenet.packages.${pkgs.stdenv.hostPlatform.system}) freenet freenet-node;

            # Upstream provides the system's libraries, or opts out of them itself.
            fixedUpstream =
              freenet.dontCargoUseSystemLibs or false
              || lib.any (input: lib.hasPrefix "pkg-config" (lib.getName input)) freenet.nativeBuildInputs;
          in
          {
            imports = [ inputs.freenet.nixosModules.default ];

            services.freenet-node = {
              enable = true;

              # nixpkgs 26.11 makes Rust builds link the system's libraries, which upstream's package doesn't provide;
              # build the bundled ones instead, like upstream does.
              package = freenet-node.override {
                freenet = freenet.overrideAttrs { dontCargoUseSystemLibs = true; };
              };

              extraArgs = [
                "--network-port"
                (toString peer.port)
                # Only on loopback, see oauth2-proxy below.
                "--ws-api-address"
                "127.0.0.1"
                "--ws-api-port"
                (toString dashboard.port)
                "--allowed-host"
                dashboard.fqdn
                # 10 GiB of hosted contracts instead of 5. The node uses at most half of the volume's available space,
                # so the volume needs more than twice this.
                "--max-hosting-disk"
                (toString (10 * 1024 * 1024 * 1024))
                # Compiled contracts kept in memory. The default of 64 MiB is too small for what the node hosts,
                # so it kept recompiling them, 1-2 s each.
                "--module-cache-budget-bytes"
                (toString (256 * 1024 * 1024))
              ];
            };

            # The login, through Keycloak, as the node has none of its own. It also has to run on this machine:
            # the node tells a delegate which app is calling only if the connection comes from loopback,
            # and without that apps can't store anything (River forgets its rooms on reload).
            services.oauth2-proxy = {
              enable = true;
              # Not 0.0.0.0, which would clash with the node's own socket on the same port.
              httpAddress = "http://${sandbox.address}:${toString dashboard.port}";
              upstream = [ "http://127.0.0.1:${toString dashboard.port}" ];
              reverseProxy = true;
              trustedProxyIP = [ self.inventory.homebase.ip ];

              provider = "oidc";
              oidcIssuerUrl = "https://${(self.lib.configOf "keycloak").services.keycloak.settings.hostname}/realms/krsnik";
              redirectURL = "https://${dashboard.fqdn}/oauth2/callback";
              clientID = "freenet";
              # A public client with PKCE: Keycloak ignores the secret, but oauth2-proxy doesn't start without one.
              clientSecretFile = pkgs.writeText "unused-client-secret" "unused";
              # Everyone the realm lets in.
              email.domains = [ "*" ];
              # The node reads the Authorization header itself, for its apps' tokens.
              passBasicAuth = false;

              extraConfig = {
                code-challenge-method = "S256";
                skip-provider-button = true;
                # Made on every start (preStart below): a restart signs the browsers out, and Keycloak signs them in again.
                cookie-secret-file = "/run/oauth2-proxy/cookie-secret";
                cookie-samesite = "lax";
                # What pages request in the background gets a 401: an open app polls every few seconds, and each poll would start
                # a login of its own, replacing the cookie of the one the user is in ("Unable to find a valid CSRF token").
                api-route = "^/(favicon.ico|freenet-notify-sw.js|dashboard-assets/|permission/(pending|events)|v[12]/(version|contract/command))";
                # Several tabs can each start a login, e.g. when the browser restores them.
                cookie-csrf-per-request = true;
                cookie-csrf-per-request-limit = 5;
                # Without the tokens, which nothing here reads and which outgrow nginx's header buffer.
                session-cookie-minimal = true;
                # An app runs in a sandboxed iframe without an origin, so browsers send no cookie with the requests for its files.
                # They are public anyway (contracts on Freenet). The API's websocket and the app's page itself need the login.
                skip-auth-route = "GET=^/v[12]/contract/web/[^/]+/.+";
                # A contract that isn't here yet is first fetched from the network; the default is 30s.
                upstream-timeout = "2m";
              };
            };
            systemd.services.oauth2-proxy = {
              # It exits while Keycloak is unreachable, which takes minutes to start when all VMs boot at once: keep trying.
              startLimitIntervalSec = 0;
              serviceConfig = {
                RestartSec = 5;
                RuntimeDirectory = "oauth2-proxy";
                RuntimeDirectoryMode = "0700";
              };
              preStart = ''
                ${lib.getExe pkgs.openssl} rand -hex 16 > /run/oauth2-proxy/cookie-secret
              '';
            };

            warnings = lib.optional fixedUpstream "freenet: upstream's package seems to support nixpkgs' system libraries now, try removing the package override in ${self.lib.relativePath __curPos.file}.";

            networking.firewall.allowedUDPPorts = [ peer.port ];
          };
      }
    );
  };
}
