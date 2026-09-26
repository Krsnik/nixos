# Logseq for Linux, packaged with Nix

Logseq (the DB-graph version, following upstream's `nightly` tag) built from
source: desktop client, web app,
sync server, publish service and Android APK. Every identity-provider and
sync/publish endpoint upstream hardcodes is configurable, so nothing is wired to
upstream's Cognito user pool, `logseq.io` or Cloudflare.

Pure: upstream's source is the flake input `logseq-src`, and every dependency is
pinned by a hash on a fetcher (`fetchFromGitHub`, `fetchPnpmDeps`, and a Maven
equivalent), so nothing resolves over the network at build time. The one
exception is `logseq-android` — see below. `nix run .#update` moves all of it to
upstream's latest nightly; see "Updating".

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
| `oidc` | resolves the login form's `aws-amplify/auth` to `modules/_oidc-auth.js` (shadow-cljs `:resolve`); see "Identity providers" |

`logseq-android` is the exception: its whole Gradle build is one fixed-output
derivation (no upstream lockfile to build a fetch-then-offline split against),
so an override must come with a matching `hash` — build once with
`hash = lib.fakeHash` and read the value out of the mismatch. The APK is
byte-reproducible, so an *unexplained* mismatch means content really changed.

Two literals are not covered by `clientConfig` and survive every override:
`REGION`/`IDENTITY-POOL-ID` in `config.cljs`, and an
`https://api.logseq.com/logseq/version` update-check ping. Neither is a
sync/publish endpoint, and the first is only ever read by amplify, which
`oidc = true` removes from the login path.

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

**Clients: any OIDC provider with `clientConfig.oidc = true`, proven for the web
app** — see "Signing in" below.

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

### Signing in: `clientConfig.oidc`

Upstream's login form (`src/main/frontend/components/user/login.cljs`) calls
`aws-amplify/auth`, which speaks Cognito's own API rather than OIDC. With
`oidc = true` the build has shadow-cljs resolve that one module to
`modules/_oidc-auth.js` instead, which implements the calls the form makes with
the OAuth2 password grant at
`https://<oauthDomain>/oauth2/token`. The form, the cljs side and the servers are
unchanged: sign-in yields the same three tokens amplify did, and everything
downstream already took plain tokens.

A self-hosted client then needs, all on the host(s) named by `apiDomain` and
`oauthDomain`, over https (the client prefixes both with `https://`):

1. **`/oauth2/token` → the provider's token endpoint.** The path is hardcoded
   for sign-in and refresh alike; Keycloak serves
   `/realms/<realm>/protocol/openid-connect/token`.
1. **`POST /file-sync/user_info` → `{"UserGroups":["rtc_2025_07_10"]}`.** This
   is upstream's user API, which nothing self-hosted implements, and the client
   fetches no graphs and starts no sync until it returns a map. `UserGroups` is
   the only key it reads. One static nginx response is the whole implementation.
1. **A `cognito:username` claim on the id token**, plus the standard `exp`,
   `sub` and `email`. `logseq-realm.json` maps it; Keycloak treats `.` in a claim
   name as nesting but `:` as literal, which is what makes that possible.

`examples/keycloak.nix` serves 1 and 2 (and the sync server) from one nginx
vhost. `checks.login` boots it with the web app on the same origin, signs in
through the real form in headless chromium and asserts that the sync server
answers the browser's `GET /graphs` with 200. It also asserts the converse: with
`user_info` failing, the browser signs in, calls it, and never reaches sync.

Limits:

- **Password grant**, so the provider's own login page never appears: no SSO,
  MFA, social login or passkeys. Authorization Code + PKCE is the upgrade; it
  needs a redirect back into the app, which is the part that differs across the
  web app, Electron (`file://`) and Capacitor.
- Sign-up and password reset in the form fail with a generic error. Accounts
  are managed at the provider.
- **Proven for the web app only.** Desktop and Android compile the same form
  and take the same `clientConfig`, but have not been driven; their origins
  (`file://`, Capacitor's) make the token POST cross-origin, so the provider has
  to allow them (Keycloak: the client's web origins).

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
to instantiate it otherwise, and nothing says so until the DB worker dies. Both
servers need `dockerTools.caCertificates`, or the JWKS fetch fails at
certificate verification against any https issuer. The web app's image also
answers `POST /file-sync/user_info` (see "Identity providers"), so `apiDomain`
can be its own host; routes are hash routes, so it needs no SPA fallback.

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
| `login` | VM, the Keycloak stack behind one TLS origin with an `oidc = true` web app: headless chromium signs in through the app's own form and the sync server answers its `GET /graphs` with 200; with `user_info` failing, it never reaches sync |
| `containers` | VM, podman: the web app image serves unprivileged with `cap_drop=ALL`, `sqlite3.wasm` comes back as `application/wasm`, and it answers the `user_info` stub |

A green build is necessary, not sufficient — every check does a runtime probe
(curl a server, grep a compiled bundle, serve files and fetch them), because
compiling only proves the derivation evaluates.

## Updating

```
nix run .#update        # needs network
```

Moves `logseq-src` to upstream's current `nightly` (and every other input to its
latest), then repairs what follows from the source: `gitlibs.json` is
regenerated by letting tools.deps resolve the builds' `deps.edn` files
(transitive git deps included), and every fixed-output hash is replaced with the
one the build reports, round after round, until the desktop app and the three
images build. It ends with them built.

What it cannot fix stops it, as it should: an upstream change that breaks one of
the `substituteInPlace` patches, or a pin that does not derive from upstream's
source — the OCaml CLI libraries in `desktop.nix`, which upstream floats on
`#main` branches, and the `mldoc` splice in `sync.nix`. Android is not updated
(its hash costs a full Gradle build); after a bump it fails with a hash mismatch
until someone updates it by hand.

Every source-derived fetcher has the upstream rev in its name. That is what makes
the hash repair safe: a fixed-output path depends only on name and hash, so a
stale hash under an unchanged name would quietly reuse the old output instead of
failing with the new one.

`.woodpecker/nightly.yaml` runs this daily and, when anything changed, commits the
result and runs `nix run .#push-images`: the three images to
`git.krsnik.at/kristian/logseq-{webapp,sync,publish}`, tagged `latest`, the
upstream commit (7 characters), and the release version when upstream tagged
that commit with one (`2.0.1`). One-time setup (the cron, the token) is in the
file's header.

## Layout

`flake.nix` is flake-parts + `import-tree ./modules`; each `modules/*.nix`
registers its own `perSystem.packages.<name>` wrapping a plain `callPackage`
function, so `.override` and ordinary overlays both keep working.

| Path | |
| - | - |
| `modules/_common.nix` | Shared FODs and helpers: `src` (from `pkgs.logseq-src`, which `flake.nix` overlays in), git libs from `gitlibs.json`, `clojureDeps` (one Maven cache for root + `deps/db-sync` + `deps/publish`), `mkPnpmDeps`, `setupSources`, `applyClientConfig`. Underscored because `import-tree` skips `/_` paths — it is build machinery, not a module |
| `modules/{desktop,webapp,sync,publish,android}.nix` | One target each; read the file header before changing one |
| `modules/checks.nix` | One check per target; the two servers share one node definition |
| `modules/containers.nix` | One OCI image per deployable target; the web app's takes `clientConfig` through to the package |
| `modules/apps.nix` | `update` and `push-images`, the two halves of the daily pipeline |
| `gitlibs.json` | Generated by `update`; every git dependency tools.deps resolves, pinned by hash |
| `.woodpecker/nightly.yaml` | The daily pipeline |
| `examples/` | The Keycloak deployment the checks boot verbatim (so it cannot rot), and the compose file |
