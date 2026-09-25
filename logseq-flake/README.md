# Logseq for Linux, packaged with Nix

Logseq 2.0.1 (the DB-graph version) built from source: desktop client, web app,
sync server, publish service and Android APK. Every identity-provider and
sync/publish endpoint upstream hardcodes is configurable, so nothing is wired to
upstream's Cognito user pool, `logseq.io` or Cloudflare.

Pure: every dependency is pinned by a hash on a fetcher (`fetchFromGitHub`,
`fetchPnpmDeps`, and a Maven equivalent), so nothing resolves over the network
at build time. The one exception is `logseq-android` — see below.

| Package | What it is |
| - | - |
| `logseq` | Desktop client (Electron) + bundled CLI |
| `logseq-webapp` | Static PWA bundle; servable from any file root, relative asset paths |
| `logseq-sync` | Sync server — `deps/db-sync`'s Node adapter, not the Worker build |
| `logseq-publish` | Publish service — `deps/publish`'s Worker on wrangler's local runtime |
| `logseq-android` | Unsigned APK (`x86_64-linux` builder only) |
| `logseq-{webapp,sync,publish}-image` | OCI images of the three deployable targets, for `examples/docker-compose.yml` |

```nix
inputs.logseq.url = "github:…";   # or path:./logseq-flake
environment.systemPackages = [ inputs.logseq.packages.${system}.logseq ];
```

## Configuration

Two mechanisms, split by what upstream made configurable. **Clients patch at
build time; servers read the environment at runtime.** There is no third path.

### Clients — `clientConfig` (build time)

The endpoints are literals in the ClojureScript sources, so they are substituted
before the cljs compile. Override any subset of `defaultClientConfig`
(`modules/_common.nix`):

```nix
inputs.logseq.packages.${system}.logseq-webapp.override {
  clientConfig = {
    apiDomain = "api.example.org";
    syncHttpBase = "https://sync.example.org";
    syncWsUrl = "wss://sync.example.org/sync/%s";
  };
}
```

| Key | Patches |
| - | - |
| `cognitoClientId`, `oauthDomain` | `deps/common/…/cognito_config.cljs` |
| `apiDomain`, `cognitoIdp`, `userPoolId` | `src/main/frontend/config.cljs` |
| `publishApiBase`, `syncHttpBase`, `syncWsUrl` | `src/main/frontend/config.cljs` |

`logseq-android` is the exception: its whole Gradle build is one fixed-output
derivation (no upstream lockfile to build a fetch-then-offline split against),
so an override must come with a matching `hash` — build once with
`hash = lib.fakeHash` and read the value out of the mismatch. The APK is
byte-reproducible, so an *unexplained* mismatch means content really changed.

Two literals are not covered by `clientConfig` and survive every override:
`REGION`/`IDENTITY-POOL-ID` in `config.cljs`, and an
`https://api.logseq.com/logseq/version` update-check ping. Neither is a
sync/publish endpoint; see "Identity providers" for why the first is moot.

### Servers — environment (runtime)

Neither server takes a `clientConfig`; neither has a build-time literal to
patch. The `COGNITO_*` names are upstream's and carry no Amazon semantics —
they are the issuer, client id and JWKS endpoint of any OIDC provider.

| Variable | Meaning |
| - | - |
| `COGNITO_ISSUER` | OIDC issuer; compared to the token's `iss` with `=`, so it must match exactly |
| `COGNITO_CLIENT_ID` | Expected `aud` (or `client_id`) claim |
| `COGNITO_JWKS_URL` | Signing keys, fetched on the first authenticated request and cached 6h |
| `DB_SYNC_PORT` | sync: listen port (default 8080) |
| `DB_SYNC_DATA_DIR` | sync: SQLite database and assets |
| `PUBLISH_IP` / `PUBLISH_PORT` | publish: listen address / port (default `0.0.0.0:8787`) |
| `PUBLISH_DATA_DIR` | publish: Durable Object + R2 state (default `/var/lib/logseq-publish`) |
| `R2_*` | publish: signs the presigned URL `GET /pages/:graph/:page/transit` returns. Placeholders are fine — the worker serves pages and assets itself |

`logseq-publish` runs on wrangler's local (workerd) runtime, not Cloudflare: the
worker keeps page metadata in a SQLite-backed Durable Object and blobs in R2,
and unlike `deps/db-sync` it has no Node adapter. The build strips everything
from `[vars]` on out of upstream's `wrangler.toml` (its Cognito pool, the
staging/prod environments, the `logseq.io` route); `CLOUDFLARE_INCLUDE_PROCESS_ENV`
replaces it. That exports the **whole** process environment into the worker's
`env`, so pass only the variables above.

Offline it logs one `getaddrinfo ENOTFOUND workers.cloudflare.com` at startup —
wrangler failing to fetch the `Request.cf` placeholder and substituting a
default. Harmless; nothing needs opening up.

## Identity providers

**Servers: any OIDC provider, and this is proven.** `verify-jwt`
(`deps/common/…/authorization.cljs`, shared by both servers) does issuer,
audience, expiry and RS256-against-JWKS — no Cognito API calls.
`examples/keycloak.nix` + `examples/logseq-realm.json` deploy both servers
against a self-hosted Keycloak realm, and `checks.sync`/`checks.publish` boot
that module verbatim, log in as the realm's test user and assert both servers
accept the token. Read the comments in `keycloak.nix` before adapting the realm
— the audience mapper is load-bearing, because a stock Keycloak access token has
`aud: ["account"]` and `azp`, not the scalar `aud` `verify-jwt` wants.

### Endpoints are settable at runtime too

`clientConfig` is not the only way to move the clients off upstream's hosts, and
usually not the one to reach for. Upstream reads two keys from `localStorage` and
exposes both in Settings, so they need no rebuild and are per-user:

| Key | Overrides |
| - | - |
| `sync-server-url` | `db-sync-http-base` and, derived from it, `db-sync-ws-url` (`https` → `wss`) |
| `publish-server-url` | the publish API base |

Setting `sync-server-url` also makes `rtc-group?` true, which is what lets a
self-hosted user past the alpha/beta gate on fetching remote graphs. So
`clientConfig`'s `syncHttpBase`/`syncWsUrl`/`publishApiBase` are really just
*compiled-in defaults* — useful for shipping a preconfigured build, not required.
The identity keys (`cognitoClientId`, `oauthDomain`, `apiDomain`, `cognitoIdp`,
`userPoolId`) have no runtime equivalent.

### Login is Cognito-only

The login UI is `LSAuthenticator` from `packages/ui/src/amplify/`, i.e.
`aws-amplify/auth` initialised with `authCognito`
(`components/user/login.cljs`). Amplify's Cognito provider speaks Cognito's own
API, not OIDC, so repointing `oauthDomain`/`userPoolId`/`cognitoClientId` at
Keycloak does **not** make sign-in work.

That is the *only* Cognito-locked step, though — everything downstream is
provider-neutral. `restore-tokens-from-localstorage` runs at startup, reads
`id-token`, `access-token` and `refresh-token` as plain `localStorage` strings,
base64-decodes the id token and checks `exp`, and on success puts the app in its
logged-in state with sync running. No Cognito call on that path. Refresh is
ordinary OAuth2 (`grant_type=refresh_token` + `client_id`, no secret).

So a token minted by your own realm can be used, with three caveats — the first
two verified by `checks.sync`, the third not:

1. **The refresh path is hardcoded.** `oauthDomain` sets only the host; the path
   is a literal `/oauth2/token`. Keycloak serves
   `/realms/<realm>/protocol/openid-connect/token`, so put a rewrite in front —
   `examples/keycloak.nix` has the one-liner. Without it, sign-in looks fine and
   dies at the first refresh.
1. **One Cognito-shaped claim.** The client reads `username` from
   `cognito:username` on the id token, plus the standard `exp`, `sub` and
   `email`. `logseq-realm.json` has a mapper emitting exactly that claim name;
   Keycloak treats `.` in a claim name as nesting but `:` as literal, which is
   what makes it possible.
1. **`api.logseq.com/file-sync/user_info` is still on the critical path**, and
   nothing here implements it. `:user/fetch-info-and-graphs` will not fetch
   graphs or start RTC unless `<user-info` — a POST to
   `https://<apiDomain>/file-sync/user_info` — returns a map. `apiDomain` is
   settable, so a stub of your own would do, but that service is not part of
   this packaging and the exact response it must return has **not** been
   established here.

Getting the sign-in button itself to work against a non-Cognito provider means
replacing that login component with a generic OIDC flow. All the Cognito
coupling sits behind one global (`window.LSAuth`, four members, one consumer), so
it is a smaller job than it sounds — `docs/self-hosted-identity.md` is the plan,
including the `user_info` question above, which gates it.

## Containers

`modules/containers.nix` builds one OCI image per deployable target — web app,
sync, publish; not desktop or Android, neither of which is a service. Each
image's contents is the package above, not a rebuild.

```
nix build path:.#logseq-sync-image && podman load -i result
```

`examples/docker-compose.yml` wires the three together (docker compose and
podman-compose alike) on ports 8080/8081/8082, matching the shape already in
production. The config split carries over exactly as above: the servers take
compose `environment:` entries, while the web app's endpoints are compiled in,
so the image takes the same `clientConfig` and you rebuild that one image:

```nix
logseq-webapp-image.override {
  clientConfig.syncHttpBase = "https://sync.example.org";
}
```

The three `LOGSEQ_OIDC_*` variables the compose file reads have no defaults, so
it fails loudly rather than quietly falling back to upstream's Cognito pool.

Two things the images have to get right that the packages do not. The web app's
nginx must serve `application/wasm` for `js/sqlite3.wasm` — the browser refuses
to instantiate it otherwise, and nothing says so until the DB worker dies — and
must fall back to `index.html`, because `frontend/routes.cljs` uses real paths,
not hash routes. Both servers need `dockerTools.caCertificates`, or the JWKS
fetch fails at certificate verification against any https issuer.

`logseq-publish-image` is ~2.6GB, nearly all of it nixpkgs' `wrangler`: that
package is the upstream pnpm *monorepo* (2.2GiB — three workerd builds plus
vitest/typescript/turbo), of which one workerd and one package are used at
runtime. Trim there if it ever matters.

## Checks

```
nix flake check
```

| Check | Asserts |
| - | - |
| `sync` | VM, Keycloak + sync: `/health` public; `/graphs` 401 without a token, 200 with a realm-minted one |
| `publish` | Same node: rendered home page and inlined static assets serve; `DELETE /pages/:g/:p` 401 without a token, 404 with a realm-minted one — past `verify-jwt`, having fetched the realm's JWKS from inside workerd |
| `webapp` | VM, nginx serves the bundle and `js/main.js` resolves |
| `desktop` | Launcher executable, bundled CLI runs, `StartupWMClass` matches the wrapper's `--class`, both cljs and OCaml halves carry the configured endpoints |
| `android` | The APK is a real APK and its bundled JS carries the configured endpoints |
| `containers` | VM, podman: the web app image serves unprivileged with `cap_drop=ALL`, `sqlite3.wasm` comes back as `application/wasm`, and `/login` falls back to `index.html` |

A green build is necessary, not sufficient — every check does a runtime probe
(curl a server, grep a compiled bundle, serve files and fetch them), because
compiling only proves the derivation evaluates.

## Layout

`flake.nix` is flake-parts + `import-tree ./modules`; each `modules/*.nix`
registers its own `perSystem.packages.<name>` wrapping a plain `callPackage`
function, so `.override` and ordinary overlays both keep working.

| Path | |
| - | - |
| `modules/_common.nix` | Shared FODs and helpers: `src`, git libs, `clojureDeps` (one Maven cache for root + `deps/db-sync` + `deps/publish`), `mkPnpmDeps`, `setupSources`, `applyClientConfig`. Underscored because `import-tree` skips `/_` paths — it is build machinery, not a module |
| `modules/{desktop,webapp,sync,publish,android}.nix` | One target each; read the file header before changing one |
| `modules/checks.nix` | One check per target; the two servers share one node definition |
| `modules/containers.nix` | One OCI image per deployable target; the web app's takes `clientConfig` through to the package |
| `examples/` | The Keycloak deployment the checks boot verbatim (so it cannot rot), and the compose file |
