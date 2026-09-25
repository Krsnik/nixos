# Logseq for Linux, packaged with Nix

Logseq 2.0.1 (the DB-graph version) built from source, with every hardcoded
identity-provider and sync/publish endpoint configurable at build time — so
none of it is wired to upstream's Cognito user pool or `logseq.io`.

| Package | What it is |
| - | - |
| `logseq` | Desktop client (Electron) |
| `logseq-webapp` | Static PWA bundle, servable from any file server |
| `logseq-sync` | Self-hostable sync server (`deps/db-sync`'s Node adapter) |
| `logseq-publish` | Self-hostable publish service (`deps/publish`'s worker on wrangler's local runtime) |
| `logseq-android` | Unsigned APK (`x86_64-linux` builder only) |

## Use it

```nix
{
  inputs.logseq.url = "github:…";   # or path:./logseq-flake

  # …
  environment.systemPackages = [ inputs.logseq.packages.${system}.logseq ];
}
```

## Point it at your own infrastructure

The client packages take a `clientConfig` argument; any subset of the keys in
`defaultClientConfig` (see `modules/_common.nix`) may be overridden, and the values are
substituted into the ClojureScript sources before they are compiled:

```nix
inputs.logseq.packages.${system}.logseq-webapp.override {
  clientConfig = {
    apiDomain = "api.example.org";
    syncHttpBase = "https://sync.example.org";
    syncWsUrl = "wss://sync.example.org/sync/%s";
  };
}
```

`logseq-android` is the exception: its Gradle build is one fixed-output
derivation, so an override there must come with a new `hash` — build once with
`hash = lib.fakeHash` and take the value from the mismatch error. See the file
header in `android.nix` for why.

Neither server takes a `clientConfig`: both read everything from the
environment at runtime.

| Variable | Meaning |
| - | - |
| `COGNITO_ISSUER` | OIDC issuer; must equal the token's `iss` exactly |
| `COGNITO_CLIENT_ID` | Expected `aud` (or `client_id`) claim |
| `COGNITO_JWKS_URL` | Where to fetch signing keys, on first authenticated request |
| `DB_SYNC_PORT` | sync: listen port (default 8080) |
| `DB_SYNC_DATA_DIR` | sync: SQLite database and assets |
| `PUBLISH_PORT` | publish: listen port (default 8787) |
| `PUBLISH_IP` | publish: listen address (default `0.0.0.0`) |
| `PUBLISH_DATA_DIR` | publish: Durable Object + R2 state (default `/var/lib/logseq-publish`) |
| `R2_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | publish: only used to sign the presigned URL `GET /pages/:graph/:page/transit` hands out; placeholders are fine when the worker serves pages itself |

The `COGNITO_*` names are upstream's; nothing about them is Amazon-specific.

`logseq-publish` runs the worker on wrangler's local (workerd) runtime rather
than Cloudflare's, because the worker keeps page metadata in a SQLite-backed
Durable Object and blobs in R2 and there is no Node build of it. Upstream's
`[vars]` block — its own Cognito pool, the staging/prod environments and the
`logseq.io` route — is stripped from `wrangler.toml` at build time; what
replaces it is `CLOUDFLARE_INCLUDE_PROCESS_ENV`, which hands the worker the
process environment. That exports *every* variable the service has, so give it
only the ones above.

With no internet access it logs one `getaddrinfo ENOTFOUND workers.cloudflare.com` at startup: that is wrangler failing to fetch the
`Request.cf` placeholder and falling back to a default. The worker serves
normally; nothing needs to be opened up for it.

## Self-hosted identity provider

`examples/keycloak.nix` + `examples/logseq-realm.json` run the sync and publish
servers against a self-hosted Keycloak realm. It is not a sketch: `checks.sync`
and `checks.publish` boot exactly that module in a VM, log in as the realm's
test user, and assert both servers accept the resulting token. Read the comments
in `keycloak.nix` before adapting it — the realm's audience mapper is
load-bearing.

**The clients are a different story.** `verify-jwt` is plain OIDC, so the sync
server is happy with any provider, but the desktop and web apps are not yet:
they depend on `aws-amplify` and call Cognito's proprietary
`AWSCognitoIdentityProviderService.InitiateAuth` (see
`src/main/frontend/handler/user.cljs`). Pointing `cognitoIdp`/`userPoolId` at
Keycloak is therefore not enough to make the apps log in against it; that part
is unfinished.

## Checks

```
nix flake check
```

- `sync` — VM: Keycloak + sync server; `/health` is public, `/graphs` is 401
  without a token and 200 with one the local realm minted.
- `publish` — VM: the same node; the worker serves its rendered home page and
  inlined static assets, `POST /pages` is 401 without a token, and with one the
  local realm minted it gets past `verify-jwt` and fails on its payload instead.
- `webapp` — VM: nginx serves the bundle; the app's entry point loads.
- `desktop` — the launcher is executable, the bundled CLI runs, the `.desktop`
  file's `StartupWMClass` still matches the wrapper's `--class`, and both the
  ClojureScript and the OCaml halves carry the configured endpoints.
- `android` — the APK is a real APK, and its bundled JS carries the configured
  endpoints.
