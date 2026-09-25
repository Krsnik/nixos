# Example: the Logseq sync server authenticating against a self-hosted Keycloak
# realm instead of upstream's Cognito user pool.
#
# This exact module is what ../tests.nix boots, so the recipe is verified, not
# aspirational. Copy both files into your configuration and import this one
# with the package:
#
#   imports = [
#     (import ./keycloak.nix { inherit (inputs.logseq.packages.${system}) logseq-sync; })
#   ];
#
# Everything marked TEST-ONLY below (plaintext passwords in the world-readable
# store, plain HTTP, a localhost hostname) has to be replaced for a real
# deployment. The parts that matter — the realm in ./logseq-realm.json and the
# three COGNITO_* variables — carry over unchanged.
{
  logseq-sync,
  keycloakPort ? 8080,
  syncPort ? 3000,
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

  # The sync server takes all of its identity config from the environment —
  # nothing is baked into the package — so switching identity providers is
  # these three values. The COGNITO_* names are upstream's and carry no Amazon
  # semantics: issuer, client id and JWKS endpoint of any OIDC provider.
  systemd.services.logseq-sync = {
    wantedBy = [ "multi-user.target" ];
    after = [
      "network.target"
      "keycloak.service"
    ];

    environment = {
      DB_SYNC_PORT = toString syncPort;
      DB_SYNC_DATA_DIR = "/var/lib/logseq-sync";
      COGNITO_ISSUER = issuer;
      COGNITO_CLIENT_ID = clientId;
      COGNITO_JWKS_URL = "${issuer}/protocol/openid-connect/certs";
    };

    serviceConfig = {
      ExecStart = lib.getExe logseq-sync;
      DynamicUser = true;
      StateDirectory = "logseq-sync";
      Restart = "on-failure";
    };
  };
}
