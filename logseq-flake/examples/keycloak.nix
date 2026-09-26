# Example: the Logseq sync and publish servers authenticating against a
# self-hosted Keycloak realm instead of upstream's Cognito user pool.
#
# This exact module is what ../modules/checks.nix boots, so the recipe is
# verified, not aspirational. Copy both files into your configuration and
# import this one with the packages:
#
#   imports = [
#     (import ./keycloak.nix {
#       inherit (inputs.logseq.packages.${system}) logseq-sync logseq-publish;
#     })
#   ];
#
# Everything marked TEST-ONLY below (plaintext passwords in the world-readable
# store, plain HTTP, a localhost hostname) has to be replaced for a real
# deployment. The parts that matter — the realm in ./logseq-realm.json and the
# three COGNITO_* variables — carry over unchanged.
{
  logseq-sync,
  logseq-publish,
  keycloakPort ? 8080,
  syncPort ? 3000,
  publishPort ? 8787,
  # Where the front end the *clients* need is served; see the nginx block below.
  frontendPort ? 9090,
  # Must match the realm in ./logseq-realm.json, and must equal the token's
  # `iss` claim character for character: verify-jwt compares them with =.
  issuer ? "http://localhost:${toString keycloakPort}/realms/logseq",
  clientId ? "logseq",
}:
{ pkgs, lib, ... }:
{
  services.keycloak = {
    enable = true;

    # TEST-ONLY: plain HTTP on localhost. A real deployment sets a public
    # hostname and TLS (sslCertificate/sslCertificateKey, or a reverse proxy
    # plus proxy-headers) — and `issuer` above must follow it.
    settings = {
      hostname = "http://localhost:${toString keycloakPort}";
      http-enabled = true;
      http-port = keycloakPort;
    };

    # TEST-ONLY: real secrets belong in a file outside the Nix store.
    initialAdminPassword = "admin";
    database.passwordFile = toString (pkgs.writeText "kc-db-password" "keycloak");

    # Imported on first start only; later edits need the admin console or
    # kcadm, not a rebuild. A path literal, not pkgs.writeText: the module
    # derives a tmpfiles target from the file's basename, and a generated
    # file's basename carries store-path context that tmpfiles rejects.
    #
    # Two things in that realm are load-bearing, and both are there because
    # verify-jwt reads `(or aud client_id)` and needs the result to be a
    # *string* equal to COGNITO_CLIENT_ID (deps/common/src/logseq/common/
    # authorization.cljs, client-id-allowed?). A stock Keycloak access token
    # has neither claim in that shape — there is no `client_id` (it is `azp`),
    # and `aud` is whatever the "audience resolve" mapper in the built-in
    # `roles` scope collected, usually the array ["account"]. So the client
    # carries an oidc-audience-mapper naming itself, *and* drops `roles` from
    # its default scopes so nothing else lands in `aud`. One audience left,
    # which Keycloak serialises as a scalar: "aud": "logseq".
    #
    # The test user also needs firstName/lastName: without them Keycloak's
    # VERIFY_PROFILE required action blocks every login with
    # "Account is not fully set up".
    realmFiles = [ ./logseq-realm.json ];
  };

  # What the *clients* need in front of the servers, on one origin. Serve the web
  # app from this same vhost (`root = "${logseq-webapp}/share/logseq-webapp"`,
  # as ../modules/checks.nix does) and build it with apiDomain and oauthDomain
  # set to this host: the client prefixes both with https://, and one origin
  # means no CORS.
  #
  # TEST-ONLY: plain HTTP on a local port. The login check puts TLS on 443 in
  # front of exactly these locations.
  services.nginx = {
    enable = true;
    virtualHosts.logseq = {
      listen = [
        {
          addr = "127.0.0.1";
          port = frontendPort;
        }
      ];
      locations = {
        # Sign-in (clientConfig.oidc) and refresh both POST to
        # https://<oauthDomain>/oauth2/token: `oauthDomain` sets only the host,
        # and Keycloak serves its token endpoint elsewhere. Without this,
        # refresh dies about an hour after sign-in. Both grants are ordinary
        # OAuth2 with a public client, which Keycloak accepts unchanged.
        "/oauth2/token".proxyPass =
          "http://127.0.0.1:${toString keycloakPort}/realms/logseq/protocol/openid-connect/token";

        # Upstream's user-info API, which nothing self-hosted implements. The
        # client will not fetch graphs or start sync until this returns a map
        # (:user/fetch-info-and-graphs), and :UserGroups is the only key it
        # reads; this group is the one that lets a user sync. checks.login
        # proves both that the stub is enough and that it is needed.
        "= /file-sync/user_info".extraConfig = ''
          default_type application/json;
          return 200 '{"UserGroups":["rtc_2025_07_10"]}';
        '';

        # The sync server, for syncHttpBase = "https://<host>/sync-server" and
        # syncWsUrl = "wss://<host>/sync-server/sync/%s".
        "/sync-server/" = {
          proxyPass = "http://127.0.0.1:${toString syncPort}/";
          proxyWebsockets = true;
        };
      };
    };
  };

  # Both servers take all of their identity config from the environment —
  # nothing is baked into either package — so switching identity providers is
  # these three values. The COGNITO_* names are upstream's and carry no Amazon
  # semantics: issuer, client id and JWKS endpoint of any OIDC provider.
  systemd.services =
    let
      identity = {
        COGNITO_ISSUER = issuer;
        COGNITO_CLIENT_ID = clientId;
        COGNITO_JWKS_URL = "${issuer}/protocol/openid-connect/certs";
      };
    in
    {
      logseq-sync = {
        wantedBy = [ "multi-user.target" ];
        after = [
          "network.target"
          "keycloak.service"
        ];

        environment = identity // {
          DB_SYNC_PORT = toString syncPort;
          DB_SYNC_DATA_DIR = "/var/lib/logseq-sync";
        };

        serviceConfig = {
          ExecStart = lib.getExe logseq-sync;
          DynamicUser = true;
          StateDirectory = "logseq-sync";
          Restart = "on-failure";
        };
      };

      logseq-publish = {
        wantedBy = [ "multi-user.target" ];
        after = [
          "network.target"
          "keycloak.service"
        ];

        environment = identity // {
          PUBLISH_PORT = toString publishPort;
          PUBLISH_DATA_DIR = "/var/lib/logseq-publish";

          # Published pages and assets are served by the worker itself; the one
          # route that hands out a presigned URL (/pages/:graph/:page/transit)
          # signs it for an R2 endpoint that does not exist when workerd runs
          # locally. Placeholders keep the signing code happy, which is exactly
          # what the existing container deployment does too.
          R2_ACCOUNT_ID = "local";
          R2_BUCKET = "logseq-publish-local";
          R2_ACCESS_KEY_ID = "local";
          R2_SECRET_ACCESS_KEY = "local";
        };

        serviceConfig = {
          ExecStart = lib.getExe logseq-publish;
          DynamicUser = true;
          StateDirectory = "logseq-publish";
          Restart = "on-failure";
        };
      };
    };
}
