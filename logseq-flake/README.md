# Logseq for Linux, packaged with Nix

Logseq 2.0.1 (the DB-graph version) built from source, with every hardcoded
identity-provider and sync/publish endpoint configurable at build time — so
none of it is wired to upstream's Cognito user pool or `logseq.io`.

| Package | What it is |
| - | - |
| `logseq` | Desktop client (Electron) |
| `logseq-webapp` | Static PWA bundle, servable from any file server |
| `logseq-sync` | Self-hostable sync server (`deps/db-sync`'s Node adapter) |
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

The sync server needs no `clientConfig`: it reads everything from the
environment at runtime.

| Variable | Meaning |
| - | - |
| `COGNITO_ISSUER` | OIDC issuer; must equal the token's `iss` exactly |
| `COGNITO_CLIENT_ID` | Expected `aud` (or `client_id`) claim |
| `COGNITO_JWKS_URL` | Where to fetch signing keys, on first authenticated request |
| `DB_SYNC_PORT` | Listen port (default 8080) |
| `DB_SYNC_DATA_DIR` | SQLite database and assets |

The `COGNITO_*` names are upstream's; nothing about them is Amazon-specific.

## Self-hosted identity provider

`examples/keycloak.nix` + `examples/logseq-realm.json` run the sync server
against a self-hosted Keycloak realm. It is not a sketch: `checks.sync` boots
exactly that module in a VM, logs in as the realm's test user, and asserts the
sync server accepts the resulting token. Read the comments in `keycloak.nix`
before adapting it — the realm's audience mapper is load-bearing.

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
- `webapp` — VM: nginx serves the bundle; the app's entry point loads.
- `desktop` — the launcher is executable, the bundled CLI runs, the `.desktop`
  file's `StartupWMClass` still matches the wrapper's `--class`, and both the
  ClojureScript and the OCaml halves carry the configured endpoints.
- `android` — the APK is a real APK, and its bundled JS carries the configured
  endpoints.
