# One check per target — the hand-run smoke tests that verified each package
# originally, made permanent. They are deliberately shallow: reachability and
# authentication, not feature coverage. Three boot a VM because the thing under
# test answers on a port; the desktop app and the APK get plain derivations,
# because there is nothing to knock on.
{ lib, ... }:
{
  perSystem =
    { pkgs, config, ... }:
    let
      # Whatever this system actually builds; the Android package only exists
      # on x86_64-linux, so only that system gets an Android check.
      packages = config.packages;

      # The endpoints the build patches into the client bundles, taken from
      # the same attrset the packages read, so a changed default cannot
      # silently diverge from what the checks assert.
      endpoints = (pkgs.callPackage ./_common.nix { }).defaultClientConfig;

      keycloakPort = 8080;
      syncPort = 3000;
      publishPort = 8787;
      frontendPort = 9090;

      # One node definition for both server checks: ../examples/keycloak.nix
      # describes the whole self-hosted stack (realm + sync + publish), so each
      # check boots it and asserts only about its own target. The system closure
      # is built once; only the boot happens twice.
      stack = {
        imports = [
          (import ../examples/keycloak.nix {
            inherit (packages) logseq-sync logseq-publish;
            inherit
              keycloakPort
              syncPort
              publishPort
              frontendPort
              ;
          })
        ];
        # Keycloak is a JVM with a PostgreSQL beside it.
        virtualisation.memorySize = 2560;
        environment.systemPackages = [
          pkgs.curl
          pkgs.jq
        ];
      };
    in
    {
      checks = {
        # The sync server against a self-hosted Keycloak realm — the claim this
        # whole project rests on (nothing hardwired to upstream's Cognito pool),
        # and the only place it is actually proven end to end. The node's entire
        # configuration is the copyable example in ../examples/keycloak.nix.
        sync = pkgs.testers.runNixOSTest {
          name = "logseq-sync";

          nodes.machine = stack;

          testScript = ''
            machine.wait_for_unit("keycloak.service")
            machine.wait_for_open_port(${toString keycloakPort})
            machine.wait_for_unit("logseq-sync.service")
            machine.wait_for_open_port(${toString syncPort})

            # Serving, and /health needs no credentials.
            machine.succeed("""curl -sSf http://localhost:${toString syncPort}/health | grep -q '"ok":true'""")

            # Everything else does.
            machine.succeed(
                "[ 401 = $(curl -so /dev/null -w %{http_code} http://localhost:${toString syncPort}/graphs) ]"
            )

            # And a token minted by the self-hosted IdP gets in: issuer, audience,
            # expiry and RS256 signature all check out against Keycloak's JWKS.
            token = machine.succeed(
                "curl -sSf -d grant_type=password -d client_id=logseq"
                " -d username=test -d password=test"
                " http://localhost:${toString keycloakPort}/realms/logseq/protocol/openid-connect/token"
                " | jq -er .access_token"
            ).strip()
            machine.succeed(
                f"[ 200 = $(curl -so /dev/null -w %{{http_code}}"
                f" -H 'Authorization: Bearer {token}' http://localhost:${toString syncPort}/graphs) ]"
            )

            # The other half of the same realm's contract: what the *clients* read.
            # Nothing here is Logseq-specific except the claim names, but each one
            # is a thing that silently degrades rather than failing loudly, so it is
            # cheaper to assert than to debug.
            import base64
            import json as jsonlib

            def claims(jwt):
                payload = jwt.split(".")[1]
                return jsonlib.loads(
                    base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4))
                )

            body = jsonlib.loads(
                machine.succeed(
                    "curl -sSf -d grant_type=password -d client_id=logseq -d scope=openid"
                    " -d username=test -d password=test"
                    " http://localhost:${toString keycloakPort}/realms/logseq/protocol/openid-connect/token"
                )
            )
            # restore-tokens-from-localstorage needs all three, and gates being
            # logged in on the refresh token specifically.
            for key in ["id_token", "access_token", "refresh_token"]:
                assert key in body, f"token response has no {key}: {sorted(body)}"

            # Exactly the claims frontend/handler/user.cljs reads off the id token.
            # `cognito:username` is a Cognito-shaped name that only exists here
            # because logseq-realm.json maps it; Keycloak treats "." in a claim name
            # as nesting but ":" as literal, which is what makes that possible.
            id_claims = claims(body["id_token"])
            for claim in ["exp", "sub", "email", "cognito:username"]:
                assert claim in id_claims, f"id_token is missing {claim}"
            assert id_claims["cognito:username"] == "test", id_claims["cognito:username"]

            # And the refresh grant the client actually sends, through the rewrite
            # that exists because the client hardcodes the /oauth2/token path.
            refreshed = jsonlib.loads(
                machine.succeed(
                    "curl -sSf -d grant_type=refresh_token -d client_id=logseq"
                    f" -d refresh_token={body['refresh_token']}"
                    " http://127.0.0.1:${toString frontendPort}/oauth2/token"
                )
            )
            for key in ["id_token", "access_token"]:
                assert key in refreshed, f"refresh response has no {key}"
            assert "cognito:username" in claims(refreshed["id_token"])
          '';
        };

        # The publish service, against the same self-hosted realm. Its own claim on
        # top of sync's: the worker runs at all outside Cloudflare — the Durable
        # Object and R2 bindings it stores page metadata and blobs in come from
        # wrangler's local runtime — and it reads its identity config off the
        # process environment rather than the [vars] block stripped from
        # upstream's wrangler.toml.
        publish = pkgs.testers.runNixOSTest {
          name = "logseq-publish";

          nodes.machine = stack;

          testScript = ''
            machine.wait_for_unit("keycloak.service")
            machine.wait_for_open_port(${toString keycloakPort})
            machine.wait_for_unit("logseq-publish.service")
            machine.wait_for_open_port(${toString publishPort})

            # Serving, and rendering: the home page comes out of render.cljs and the
            # static assets out of resources shadow-cljs inlined into the bundle.
            machine.succeed(
                "curl -sSf http://localhost:${toString publishPort}/ | grep -q '<title>Logseq Publish'"
            )
            machine.succeed("curl -sSf -o /dev/null http://localhost:${toString publishPort}/static/publish.js")

            # Touching a published page needs a token. DELETE rather than POST
            # because it takes no payload, so the only thing under test is auth.
            def delete_page(auth=""):
                return machine.succeed(
                    "curl -so /dev/null -w %{http_code} -X DELETE " + auth
                    + " http://localhost:${toString publishPort}/pages/no-such-graph/no-such-page"
                ).strip()

            code = delete_page()
            assert code == "401", f"unauthenticated DELETE returned {code}, not 401"

            # And a token minted by the self-hosted realm gets past verify-jwt —
            # which also means the worker reached the realm's JWKS endpoint from
            # inside workerd. 404, because the page it would delete is not there.
            token = machine.succeed(
                "curl -sSf -d grant_type=password -d client_id=logseq"
                " -d username=test -d password=test"
                " http://localhost:${toString keycloakPort}/realms/logseq/protocol/openid-connect/token"
                " | jq -er .access_token"
            ).strip()
            code = delete_page(f"-H 'Authorization: Bearer {token}'")
            assert code == "404", f"authenticated DELETE returned {code}, not 404"
          '';
        };

        # The whole logged-in path of the *client* against a self-hosted realm:
        # a real browser signs in through the app's own login form, and gets as
        # far as asking the sync server for its graphs. That needs two things
        # upstream does not ship: the OIDC stand-in for amplify
        # (clientConfig.oidc, see _oidc-auth.js), and POST /file-sync/user_info,
        # which gates the whole flow (:user/fetch-info-and-graphs gives up
        # silently unless it returns a map). So this proves both halves of the
        # latter too: with the stub failing the browser never reaches sync, with
        # it in place it does.
        login = pkgs.testers.runNixOSTest {
          name = "logseq-login";

          nodes.machine =
            let
              webapp = packages.logseq-webapp.override {
                # One origin for everything the client talks to: the app, the
                # user_info stub, the token endpoint and the sync server. The
                # client hardcodes https:// in front of apiDomain and
                # oauthDomain, and one origin means no CORS to get right.
                clientConfig = {
                  oidc = true;
                  apiDomain = "localhost";
                  oauthDomain = "localhost";
                  cognitoClientId = "logseq";
                  syncHttpBase = "https://localhost/sync-server";
                  syncWsUrl = "wss://localhost/sync-server/sync/%s";
                };
              };
              # TEST-ONLY: the browser runs with --ignore-certificate-errors.
              cert = pkgs.runCommand "localhost-cert" { nativeBuildInputs = [ pkgs.openssl ]; } ''
                mkdir $out
                openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /CN=localhost \
                  -keyout $out/key.pem -out $out/cert.pem
              '';
              # Evaluates one JavaScript expression in the browser's page over the
              # DevTools protocol and prints the result; fails on an exception.
              cdp-eval =
                pkgs.writers.writePython3Bin "cdp-eval"
                  {
                    libraries = [ pkgs.python3Packages.websocket-client ];
                  }
                  ''
                    import json
                    import sys
                    import urllib.request
                    import websocket

                    tabs = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json"))
                    page = next(t for t in tabs if t["type"] == "page")
                    ws = websocket.create_connection(
                        page["webSocketDebuggerUrl"], suppress_origin=True
                    )
                    ws.send(json.dumps({
                        "id": 1,
                        "method": "Runtime.evaluate",
                        "params": {"expression": sys.argv[1], "returnByValue": True},
                    }))
                    while (reply := json.loads(ws.recv())).get("id") != 1:
                        pass
                    result = reply["result"]
                    if "exceptionDetails" in result:
                        sys.exit(json.dumps(result["exceptionDetails"]))
                    print(result["result"].get("value"))
                  '';
            in
            {
              imports = [ stack ];
              virtualisation.memorySize = lib.mkForce 4096;
              environment.systemPackages = [
                pkgs.chromium
                cdp-eval
              ];

              # The example's front end, verbatim, plus what it leaves to the
              # deployer: TLS, and the web app itself on the same origin.
              services.nginx.virtualHosts.logseq = {
                listen = lib.mkForce [
                  {
                    addr = "127.0.0.1";
                    port = 443;
                    ssl = true;
                  }
                ];
                onlySSL = true;
                sslCertificate = "${cert}/cert.pem";
                sslCertificateKey = "${cert}/key.pem";
                root = "${webapp}/share/logseq-webapp";
                # Fails while /run/no-user-info exists, so one boot covers both
                # cases.
                locations."= /file-sync/user_info".extraConfig = lib.mkBefore ''
                  if (-f /run/no-user-info) { return 500; }
                '';
              };
            };

          testScript = ''
            machine.wait_for_unit("keycloak.service")
            machine.wait_for_open_port(${toString keycloakPort})
            machine.wait_for_unit("logseq-sync.service")
            machine.wait_for_unit("nginx.service")

            access_log = "/var/log/nginx/access.log"
            machine.succeed("touch /run/no-user-info")

            machine.succeed(
                "systemd-run --unit=browser -- chromium --headless --no-sandbox"
                " --ignore-certificate-errors --enable-logging=stderr --v=0"
                " --remote-debugging-port=9222 --user-data-dir=/root/chromium"
                " https://localhost/#/login"
            )

            # Sign in through the app's own form, as a user would. Retried until
            # the app has booted far enough to render it; submitted exactly once.
            machine.wait_until_succeeds(
                """cdp-eval '(() => {
                  const email = document.querySelector("#email");
                  if (!email) {
                    // The router uses hash routes, and first boot (a demo graph
                    // being created) navigates home once.
                    location.hash = "#/login";
                    throw "no login form yet";
                  }
                  const set = (el, v) => {
                    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(el, v);
                    el.dispatchEvent(new Event("input", { bubbles: true }));
                  };
                  set(email, "test@example.com");
                  set(document.querySelector("#password"), "test");
                  email.form.requestSubmit();
                })()'""",
                timeout=300,
            )

            # Signed in: the app now holds a token and asks for user_info. While
            # that fails it goes no further.
            machine.wait_until_succeeds(f"grep -q 'POST /file-sync/user_info .* 500' {access_log}", timeout=120)
            machine.sleep(60)
            machine.fail(f"grep -q /sync-server/ {access_log}")

            # With the stub in place, a reload — which restores the session from
            # what sign-in stored, refresh token included — reaches the sync
            # server: 200, not 401, so the realm's token got past verify-jwt.
            machine.succeed("rm /run/no-user-info")
            machine.succeed("cdp-eval 'location.reload()'")
            machine.wait_until_succeeds(f"grep -q 'GET /sync-server/graphs .* 200' {access_log}", timeout=300)
          '';
        };

        # The web app is a static tree with relative asset paths, so "does it work"
        # means: point any plain file server at it and the app's entry point loads.
        webapp = pkgs.testers.runNixOSTest {
          name = "logseq-webapp";

          nodes.machine = {
            services.nginx = {
              enable = true;
              virtualHosts."localhost".root = "${packages.logseq-webapp}/share/logseq-webapp";
            };
            environment.systemPackages = [ pkgs.curl ];
          };

          testScript = ''
            machine.wait_for_unit("nginx.service")
            machine.wait_for_open_port(80)
            machine.succeed("curl -sSf http://localhost/ | grep -q '<title>Logseq'")
            # index.html pulls in ./js/main.js; if that 404s the app is a blank page.
            machine.succeed("curl -sSf -o /dev/null http://localhost/js/main.js")
          '';
        };

        # The container images. Only the web app's gets a check: it is the one
        # with logic of its own (an nginx config that has to serve
        # application/wasm for sqlite3.wasm and the user_info stub, from an
        # unprivileged process). The sync and
        # publish images are thin wrappers around packages `sync`/`publish`
        # already cover, and the publish image is ~2.6GB, which is a lot of VM
        # disk for "the binary we already tested still starts".
        containers = pkgs.testers.runNixOSTest {
          name = "logseq-containers";

          nodes.machine = {
            virtualisation.oci-containers = {
              backend = "podman";
              containers.logseq-webapp = {
                imageFile = packages.logseq-webapp-image;
                image = "logseq-webapp:latest";
                ports = [ "8080:8080" ];
                # Same shape as examples/docker-compose.yml: nginx cannot setuid
                # with no capabilities, so it starts unprivileged instead.
                extraOptions = [
                  "--user=65534:65534"
                  "--cap-drop=ALL"
                  "--security-opt=no-new-privileges=true"
                ];
              };
            };
            # Loading a layered image and running podman needs room.
            virtualisation.diskSize = 4096;
            environment.systemPackages = [ pkgs.curl ];
          };

          testScript = ''
            machine.wait_for_unit("podman-logseq-webapp.service")
            machine.wait_for_open_port(8080)

            machine.succeed("curl -sSf http://localhost:8080/ | grep -q '<title>Logseq'")

            def content_type(path):
                return machine.succeed(
                    f"curl -sSf -o /dev/null -w %{{content_type}} http://localhost:8080/{path}"
                ).strip()

            # The browser refuses to instantiate sqlite3.wasm as anything else,
            # and a wrong type here is invisible until the DB worker dies.
            assert content_type("js/sqlite3.wasm") == "application/wasm"
            assert content_type("js/main.js").startswith("application/javascript")

            # The user_info stub, so apiDomain can point at this image.
            machine.succeed(
                "curl -sSf -X POST http://localhost:8080/file-sync/user_info"
                " | grep -q rtc_2025_07_10"
            )
          '';
        };

        # No port to knock on, so check what a desktop install has to get right:
        # the launcher runs, the window manager can match the icon, and both halves
        # of the endpoint patching (ClojureScript bundle and OCaml CLI bundle, which
        # are substituted separately) actually landed.
        desktop =
          pkgs.runCommand "logseq-desktop-check"
            {
              nativeBuildInputs = [ pkgs.nodejs ];
            }
            ''
              app=${packages.logseq}

              test -x "$app/bin/logseq"

              # StartupWMClass must stay in sync with the wrapper's --class=Logseq,
              # or the taskbar shows a generic icon while the app picker looks fine.
              grep -q '^StartupWMClass=Logseq$' "$app/share/applications/Logseq.desktop"

              # The CLI half runs headless, so actually run it.
              node "$app/share/logseq/logseq-cli.js" --help | grep -q '^Usage: logseq'

              grep -q '${endpoints.apiDomain}' "$app/share/logseq/js/main.js"
              grep -q '${endpoints.syncHttpBase}' "$app/share/logseq/logseq-cli.js"

              touch $out
            '';
      }
      // lib.optionalAttrs (packages ? logseq-android) {
        # Android's build is one big fixed-output derivation, so the risk is not
        # "does it compile" but "did that FOD produce a real APK" — and whether the
        # client config reached the web assets Capacitor ships inside it.
        android =
          pkgs.runCommand "logseq-android-check"
            {
              nativeBuildInputs = [ pkgs.unzip ];
            }
            ''
              apk=${packages.logseq-android}/app-release-unsigned.apk

              for entry in AndroidManifest.xml classes.dex resources.arsc; do
                unzip -l "$apk" "$entry" | grep -q "$entry"
              done

              unzip -p "$apk" assets/public/js/main.js | grep -q '${endpoints.apiDomain}'

              touch $out
            '';
      };
    };
}
