# Logseq Linux Client + Self-Hosted Stack

## Goal

Package Logseq (the new DB-graph version, following upstream's `nightly` tag)
for Linux with Nix, and extend that to a fully self-hostable stack: web
app, sync server, publish service, Android app — each with its own
identity provider (self-hosted Keycloak) and sync/publish endpoints
configurable at build time, so none of it is hardwired to upstream's
Cognito pool or `logseq.io`/`logseq.com`.

## Current state (2026-09-26)

This repository is a standalone flake (inputs: nixpkgs, flake-parts,
import-tree, and upstream's source as `logseq-src`), consumed by the NixOS
configuration at git.krsnik.at/kristian/nixos as a submodule (see Resources for
why), where your workstation installs
the desktop package through home-manager — so it tracks nightly too. Every
target below is verified with `nix build path:.#<target>`, not just evaluated,
and by a check in `modules/checks.nix` (`nix flake check`).

**Tracking nightly (2026-09-26).** Upstream's source is the flake input
`logseq-src` following the `nightly` tag. `nix run .#update` bumps every
input, regenerates `gitlibs.json` by letting tools.deps resolve (transitive git
deps included — `rfx` only arrives via `hsx`), and repairs every fixed-output
hash from the build's own "specified/got" reports until the desktop app and the
three images build. `.woodpecker/nightly.yaml` runs that daily, commits, and
`nix run .#push-images` pushes the images (`latest`, the upstream commit, and
the version when upstream tagged that commit). Verified on nightly `b755893`:
the updater repaired four hashes by itself and stopped, correctly, on the one
thing it cannot fix — upstream deleted `packages/ui` and moved the login form
into cljs. After porting that by hand, all six non-Android checks pass there,
`login` included. Every source-derived fetcher carries the upstream rev in its
name; that is what makes the hash repair safe (see README "Updating").

**Runner TODO.** The pipeline assumes a Woodpecker agent big enough to compile
Logseq (6-8 GB RAM for the cljs build, tens of GB of store); the current
woodpecker-agents VM (2.5 GB / 10 GB) is not. The plan is a Nix cache shared
across the home network, so a run only rebuilds what upstream changed.

|Check|What it proves|
|-|-|
|`sync`|VM: Keycloak realm + sync server. `/health` public, `/graphs` 401 without a token and **200 with one the local realm minted** — the self-hosted-IdP claim, proven. Also asserts the *client* side of the same realm's contract: the id token carries `exp`/`sub`/`email`/`cognito:username`, and the refresh grant works through the hardcoded-`/oauth2/token` rewrite|
|`webapp`|VM: nginx serves the bundle, the app entry point loads|
|`desktop`|Launcher executable, bundled CLI runs, `StartupWMClass` matches the wrapper's `--class`, both the cljs and OCaml halves carry the configured endpoints|
|`publish`|VM: the same node as `sync`. The worker runs outside Cloudflare at all (its Durable Object + R2 bindings come from wrangler's local runtime), serves its rendered home page and inlined static assets, `DELETE /pages/:g/:p` is 401 without a token and **404 with one the local realm minted** — past `verify-jwt`, having fetched the realm's JWKS from inside workerd|
|`android`|The APK is a real APK and its bundled JS carries the configured endpoints|
|`login`|VM: the same stack behind one TLS nginx origin with an `oidc = true` web app. Headless chromium signs in **through the app's own login form** against the realm, and the sync server answers the browser's `GET /graphs` with 200. Also the converse: with `user_info` failing, the browser signs in, calls it, and never reaches sync|
|`containers`|VM running podman: the web app image serves unprivileged under `cap_drop=ALL`, `js/sqlite3.wasm` comes back as `application/wasm`, and it answers the `user_info` stub|

|Target|Package|Status|`clientConfig` override|
|-|-|-|-|
|Desktop (Electron)|`packages.logseq`|done|yes, free (`.override { clientConfig = {...}; }`)|
|Web app (static PWA)|`packages.logseq-webapp`|done|yes, free — **verified end-to-end** by grepping the compiled bundle for an overridden `apiDomain`|
|Sync server|`packages.logseq-sync`|done|n/a — config is already runtime env vars, not build-time patching|
|Android app|`packages.logseq-android`|done, *impure stepping stone*|yes, but **also requires overriding `hash`** (see below)|
|Publish service|`packages.logseq-publish`|done|n/a — like sync, config is runtime env vars, not build-time patching|
|Container images|`packages.logseq-{webapp,sync,publish}-image`|done|webapp's image takes `clientConfig` straight through to the package; the servers' take none, same as the packages|

### Desktop client

Fully done: pure (every dependency is a fetcher-shaped FOD — no
`outputHash` on anything that also compiles), configurable identity
provider and sync/publish endpoints via `clientConfig`, the app-picker/
taskbar icon mismatch fixed (`--class=Logseq` in the wrapper), the
`clojure` package's `getExe` eval warning gone (CLI built from source via
`ocamlPackages` instead of patching a bundle). The Wayland/Vulkan ozone
warning at startup is upstream Chromium noise, not a packaging bug.

### Web app (`packages.logseq-webapp`)

Static PWA bundle, no Electron/keytar/CLI. Built via upstream's own `pnpm release-app` script. `index.html` uses relative asset paths, so the output
tree is servable as-is from any static-file root — no special server
config needed (verified with `python -m http.server` + `curl`).

`clientConfig` override verified for real, not just evaluated: built with
a custom `apiDomain`, then grepped the compiled `main.js` — the new value
is in the URL-construction code, the old one is gone from that context.
**One residual gap found and not yet fixed**: a separate hardcoded
`"https://api.logseq.com/logseq/version"` literal (an update-check ping)
survives every override; it's a different string than the ones
`applyClientConfig` patches. Low priority (not an identity/sync/publish
endpoint) but worth knowing before calling any target's endpoint
overriding "complete."

### Sync server (`packages.logseq-sync`)

`deps/db-sync`'s documented plain-Node adapter (not the Cloudflare Worker
build upstream deploys). Config is already runtime env vars
(`COGNITO_ISSUER`, `COGNITO_CLIENT_ID`, `COGNITO_JWKS_URL`, `DB_SYNC_*`) —
no build-time patching needed or possible here, which is *why* this
target has no `clientConfig` parameter at all (there's nothing for it to
do). Verified live: ran the binary with a throwaway data dir and fake
Cognito env vars, curled it — `GET /` → 404, `GET /sync/x` → 401 (auth
enforced), proving the server actually functions.

Getting here needed two nixpkgs-specific fixes, both in project memory:
`npm_config_nodedir=${nodejs}` for `better-sqlite3`'s native build, and a
`fetchzip` splice to work around `fetchPnpmDeps` silently dropping one
npm package (`mldoc`) from its fetched store on every attempt.

### Android app (`packages.logseq-android`) — impure stepping stone

Explicit, user-approved compromise: the **whole Gradle build is wrapped as
one fixed-output derivation**, unlike every other target here, because
Gradle has no lockfile upstream to build a fetch-then-offline-build split
against (the pattern `clojureDeps`/`pnpmDeps` use everywhere else).
Consequences, both documented in the file header:

- `clientConfig` overrides work, but **you must also override `hash`**
  (build once with `hash = lib.fakeHash` to discover the real value — the
  standard FOD-override dance, not a new mechanism).
- Any change to the derivation's inputs forces a rebuild, and because the hash
  is declared it then has to still match. **Measured 2026-09-25: the APK is
  byte-reproducible.** Bumping `clojureDeps` (a new Maven coordinate, no change
  to what the app compiles to) produced a *different* APK hash than the one on
  record, but the next input change — factoring `preConfigure` into
  `setupSources`, which cannot reach the APK's contents — reproduced that new
  hash exactly. So Gradle/AGP output here is deterministic; the earlier
  mismatch means the original recorded hash predates some input change, not
  that the build wanders. Treat an unexplained mismatch as a real content
  change worth understanding, not as expected noise.

Produces a real unsigned `app-release-unsigned.apk` (~39.5MB). Getting a
real `assembleRelease` to succeed under this system's sandboxed Nix
(`sandbox = true`, so only FODs get network) needed three separate fixes,
all in project memory (`logseq-android-package.md`):

1. `androidenv` needs `allowUnfree` + `android_sdk.accept_license`, set by
   re-importing nixpkgs locally rather than threading it through the flake.
1. **AAPT2 "Daemon startup failed"**, in two independent layers: the SDK's
   own `build-tools/*/aapt2` needs `autoPatchelfHook` (excluding
   renderscript's on-device-only `.so` files from the scan), **and**
   separately AGP downloads its *own* aapt2 from Google's Maven repo at
   build time that patching the SDK alone never reaches — fixed with
   `-Pandroid.aapt2FromMavenOverride=<patched aapt2 path>`.
1. Some AAR subprojects (`@aparajita/capacitor-secure-storage`) pin a
   `build-tools` version Gradle tries to auto-install mid-build, which
   fails against a read-only SDK — fixed by pre-including every version
   any subproject wants in `buildToolsVersions`.

**Purity follow-up, scoped but not started**: capture `~/.gradle/caches`
from one real network build into its own FOD (same philosophy as
`clojureDeps`/`pnpmDeps`), then run `./gradlew --offline assembleRelease`
against it in an ordinary (non-FOD) derivation. That would make
`clientConfig` overrides free (no hash dance) and give normal per-input
rebuilds. Not attempted — the dependency set is large enough that even the
capture step needs its own iteration budget, and it wasn't the priority
this round (impure-first was the explicit choice).

### Publish service (`packages.logseq-publish`)

Done — and the plan this was written against turned out to be **wrong on its
central premise**, which is worth recording:

> "Because there's no env-var config path, making it configurable will need the
> same build-time `clientConfig` patching mechanism the client targets use."

There is no hardcoded endpoint in `deps/publish` to patch. Every Cognito value
and R2 credential is read off the **worker's `env` binding at request time**
(`aget env "COGNITO_ISSUER"` etc. in `src/logseq/publish/common.cljs`, and
`deps/common/src/logseq/common/authorization.cljs`, which the worker shares with
sync). `deps/publish` never requires `cognito_config.cljs` — that file is
client-side only, so `applyClientConfig` was never going to touch this target
either. What upstream's `worker/wrangler.toml` `[vars]` block does is feed those
env values at *deploy* time; the package strips everything from `[vars]` on (its
Cognito pool, the staging/prod environments, the `logseq.io` custom domain) and
sets `CLOUDFLARE_INCLUDE_PROCESS_ENV=true` instead, so the worker gets
`process.env`. Net result: **`logseq-publish` takes no `clientConfig`, exactly
like `logseq-sync`** — config is plain runtime env vars. The `grep -q '^\[vars\]'`
before the `sed` in `installPhase` is there so the build fails loudly rather
than silently shipping upstream's pool if that block ever moves.

The only hardcoded URLs left in `deps/publish` are `asset.logseq.com` links to a
social banner and a favicon in `render.cljs` — cosmetic, not identity/sync/
publish endpoints. Same class of residual gap as the webapp's version-check
ping.

**Runtime: wrangler's local (workerd) runtime, not Node.** The worker stores page
metadata in a SQLite-backed Durable Object and blobs in R2. Unlike `deps/db-sync`
there is no Node adapter to build instead, and both of those bindings are
workerd features — a Node HTTP shim would have to reimplement them. `pkgs.wrangler`
(4.93.0, ships its own workerd) provides both in local mode, which is also what
the existing production deployment does with the third-party image. Verified: no
network needed at startup, DO and R2 bindings resolve, `COGNITO_*` arrive on
`env`.

Two non-obvious runtime facts, both worked out empirically and now in the
launcher's comments:

1. wrangler resolves `main` **relative to the config file** and puts its own
   esbuild scratch dir (`.wrangler/tmp`) beside it — so the config cannot stay
   in the read-only store. The launcher links `dist/` and `wrangler.toml` into
   `$PUBLISH_DATA_DIR` and runs from there. This is a hand-written script rather
   than `makeWrapper` precisely because there is work to do before `exec`.
1. `node_modules` has to be a **symlink farm, not one symlink** to the store
   directory: miniflare caches its `Request.cf` placeholder in
   `node_modules/.mf`, and a read-only `node_modules` turns that into an ENOENT
   stack trace on every reload (non-fatal, but it looks like a real failure).
   `shopt -s dotglob` so pnpm's own symlinks into `.pnpm/` and `.bin/` come
   along.

Build side, as predicted: `deps/publish` has its own `package.json`/
`pnpm-lock.yaml` (one `mkPnpmDeps` call, third call site) and needed one more
`clj -P` pass in the shared `clojureDeps` cache — its `deps.edn` pins no
`org.clojure/clojurescript`, so shadow-cljs drags in 1.12.145 next to root's
1.12.134. Every *other* Maven coordinate it names was already covered by root's,
as the earlier research said.

One prediction that did *not* hold: the `mldoc` splice `sync.nix` carries is
not needed here, so the `fetchzip` was written, found redundant and deleted.
Chasing why exposed a **wrong diagnosis in `sync.nix`**, since corrected there:
`fetchPnpmDeps` never "silently dropped" mldoc. `deps/db-sync/package.json`
simply does not declare it — nor does its lockfile — while its `deps.edn` pulls
in `logseq/outliner` as a `:local/root`, whose cljs reaches the `["mldoc"]`
require, so the compiled `node-adapter.js` needs a package db-sync never asked
for. `deps/publish` declares `mldoc` itself, which is the whole difference. The
old comment's exit condition ("drop this if a future fetchPnpmDeps/pnpm bump
stops reproducing it") was therefore unreachable, and would have cost the next
reader a hunt for a fetcher bug that does not exist.

## Container images + compose

Done. `modules/containers.nix` builds one
`dockerTools.buildLayeredImage` per deployable target — web app, sync, publish
— each wrapping the package that already exists rather than rebuilding
anything, and `examples/docker-compose.yml` wires the three on
ports 8080/8081/8082 to match the shape already in production. All three were
loaded into podman and probed by hand; the web app's image also has a
`containers` check (VM + podman) because it is the only one with logic of its
own.

The config split carries over intact and the images do **not** invent a second
mechanism: the servers take compose `environment:` entries, and the web app's
image is a `callPackage` function taking the same `clientConfig` the package
does, passed straight through. Verified end to end rather than assumed — built
`logseq-webapp-image.override { clientConfig.apiDomain = "…"; }`, unpacked the
resulting layer and grepped the compiled `main.js`: the custom domain is in the
URL-construction code, and the only surviving `api.logseq.com` is the known
`/logseq/version` update-check literal `applyClientConfig` never covered.

Four things worth knowing, none of which were obvious up front:

1. **The web app's nginx must serve `application/wasm` for `js/sqlite3.wasm`.**
   The browser refuses to instantiate it as anything else, and nothing says so
   until the DB worker dies. nixpkgs' `nginx` ships a `mime.types` that covers
   wasm, so including it is enough — but a hand-written server config or a
   minimal file server (`darkhttpd` and friends) would silently get this wrong.
1. **It also answers `POST /file-sync/user_info`** with the one-line stub (see
   "Self-hosted identity" below), so `apiDomain` can be the image's own host.
   An earlier version had a `try_files … /index.html` SPA fallback here,
   justified by "routes are real paths" — **wrong**: the router uses hash routes
   (`{:use-fragment true}`), so it was removed.
1. **Both server images need `dockerTools.caCertificates`.** The JWKS fetch
   fails at certificate verification against any https issuer otherwise —
   invisible in the VM checks, where Keycloak is plain HTTP.
1. **nginx cannot drop privileges under `cap_drop: ALL`** (no `CAP_SETUID`), so
   the compose file and the check run that container as `65534:65534` and the
   image gives `/tmp` mode 1777 for nginx's pid file. `nginx -e /dev/stderr` is
   also needed, or every start logs a bogus "could not open error log file"
   alert before it parses the config.

`logseq-publish-image` is ~2.6GB, and ~2.2GiB of that is nixpkgs' `wrangler`,
which packages the upstream pnpm *monorepo*: three workerd builds at ~118MB
each plus vitest/typescript/turbo/every-platform esbuild, of which one workerd
and one package are used at runtime. Marked with a `ponytail:` comment rather
than trimmed — trimming means guessing which files wrangler loads, and the fix
belongs in the nixpkgs package, not here.

## Next up

### 1. Self-hosted identity — done for the web app

`./docs/self-hosted-identity.md` is the record (what was proven,
how, and the traps); README "Identity providers" is the user-facing version.
In short:

- **`user_info` is one nginx `return`.** `POST https://<apiDomain>/file-sync/user_info`
  → `{"UserGroups":["rtc_2025_07_10"]}` is sufficient, and `checks.login` shows
  it is necessary (500 → the client never contacts sync). It lives in
  `examples/keycloak.nix`'s front-end vhost and in the web app image.
- **Sign-in: `clientConfig.oidc = true`** has shadow-cljs resolve the login
  form's `aws-amplify/auth` to `modules/_oidc-auth.js` (four functions, OAuth2 password grant at
  `https://<oauthDomain>/oauth2/token`). Upstream's own form and every line of
  cljs are unchanged; the refresh token rides amplify's own localStorage key
  into `auto-fill-refresh-token-from-cognito!`. Default builds are
  byte-identical (drvPaths compared, Android's FOD hash unaffected).

Still open: **Authorization Code + PKCE** (SSO/MFA at the provider; the redirect
back into the app is the per-platform part), and **driving desktop/Android
sign-in**, which compile the same form but have never been executed.

### 2. Android purity

Android is left out of the daily update (re-resolving its mega-FOD costs a full
Gradle build and an Android SDK per run), so since the move to nightly its hash
is stale: it fails with a mismatch until updated by hand. The fix below is also
what would let it join the update.

Scoped, not started: capture `~/.gradle/caches` from one real network build into
its own FOD (same philosophy as `clojureDeps`/`pnpmDeps`), then run
`./gradlew --offline assembleRelease` against it in an ordinary derivation. That
would make `clientConfig` overrides free and give normal per-input rebuilds. The
dependency set is large enough that the capture step needs its own iteration
budget.

### 3. Literals `clientConfig` still misses

`REGION` and `IDENTITY-POOL-ID` in `src/main/frontend/config.cljs` (read only by
amplify, so moot with `oidc`), plus the
`https://api.logseq.com/logseq/version` update-check ping.

## Boundaries (intentionally not touched)

- The live production deployment
  (`./modules/system/hosts/server/hypervisor/services/logseq.nix` — podman
  `oci-containers` running `ghcr.io/yshalsager/logseq-selfhost-*` images,
  domains `notes.krsnik.at`/`sync.notes.krsnik.at`/`blog.krsnik.at`) is
  **not** touched by any of this work and shouldn't be, without being
  asked explicitly — it's a running service with real data.
- No NixOS service module with options (`services.logseq.*`) exists for any
  of these packages. `./examples/keycloak.nix` has plain systemd
  units for the sync and publish servers and `modules/checks.nix` an nginx vhost
  for the web app, but those are copyable example config, not an interface —
  write a module when there is a second consumer, not before.

## Architecture

Everything lives in `./`, its own flake with nixpkgs as its
only input — nothing in it reaches outside the `pkgs.*` args `callPackage`
hands it, so it can be moved to its own repository as-is. The move was
verified derivation-for-derivation: all four `drvPath`s were byte-identical
before and after.

- `modules/_common.nix` — shared FODs/helpers, returns a plain attrset (not a
  derivation): `src`, git-lib sources + `setupGitLibs`, `fakeGit`,
  `fetchDeps` (the fetcher-shaped Maven-FOD helper), `clojureDeps`
  (covers root **and** `deps/db-sync`'s **and** `deps/publish`'s Maven deps in
  one shared cache — see the comment there before adding a new Maven FOD for
  anything), `pnpmDepsRoot`/`pnpmDepsUi`, `mkPnpmDeps` (helper for any
  standalone `--ignore-workspace` pnpm subproject — four real call sites now),
  `pnpmStoreHelper`, `setupSources` (the identical opening every target's
  `preConfigure` had — writable HOME, `packageManager` pins stripped from every
  package.json the build reads, git libs linked, offline-pnpm helper defined;
  five call sites, factored out of five copies),
  `defaultClientConfig`/`applyClientConfig` (which, with `oidc`, also swaps in
  `modules/_oidc-auth.ts` — underscored, like `_common.nix`, so import-tree
  skips it).
- `modules/desktop.nix` — the Electron client; everything genuinely desktop-only
  (OCaml/melange CLI toolchain, keytar, the desktop item) lives here.
- `modules/webapp.nix` — static web bundle, a strict subset of desktop's pipeline.
- `modules/sync.nix` — the sync server; env-var config, own pnpm/Maven fetches.
- `modules/publish.nix` — the publish service; the only target that ships a
  hand-written launcher instead of `makeWrapper`, and the only one whose
  runtime is `wrangler`/workerd rather than Node or a browser. Read its header
  before assuming it needs `clientConfig`; it doesn't, and the reason is
  structural.
- `modules/android.nix` — the Android app; see its own section above for why it's
  structurally different from the rest (one mega-FOD).
- `flake.nix` — flake-parts `mkFlake`, `systems`, and
  `imports = [ (inputs.import-tree ./modules) ]`; the same shape as this
  configuration's own flake.
- Each target file above is itself a flake-parts module that registers its
  own `perSystem.packages.<name>`, wrapping a plain `callPackage` function
  — so `.override { clientConfig = ...; }` still works and the derivations
  stay usable from an ordinary overlay. `_common.nix` keeps its underscore
  because import-tree skips any path containing `/_`: it is shared build
  machinery, not a module. A per-system restriction belongs to the package
  that has it (`modules/android.nix` gates its own attribute on
  x86_64-linux) — but *inside* `packages`, never around the whole
  `perSystem` module, or flake-parts can no longer statically rule out a
  `formatter` output and `nix flake check` fails.
- `modules/containers.nix` — one OCI image per deployable target (web app,
  sync, publish). The web app's is a `callPackage` function taking
  `clientConfig` through to the package; the servers' take none, because the
  packages don't either.
- `modules/checks.nix` — one check per target, reading `config.packages`
  from the same `perSystem`; anything that answers on a port gets a NixOS VM
  test (`pkgs.testers.runNixOSTest`) — the two servers share one node
  definition, the `stack` binding, so the Keycloak example is described once —
  while the desktop app and the APK get plain `runCommand` derivations, because
  neither has a port to knock on.
- `examples/keycloak.nix` + `examples/logseq-realm.json` — a copyable
  self-hosted-IdP deployment of *both* servers that `modules/checks.nix` boots
  verbatim (the `sync` and `publish` checks share one node definition), so the
  example cannot rot. Read its comments before adapting the realm.
- `examples/docker-compose.yml` — the three images as a stack, podman- and
  docker-compatible. Its three `LOGSEQ_OIDC_*` variables have no defaults on
  purpose, so it fails loudly rather than quietly falling back to upstream's
  Cognito pool.
- `README.md` — the outward-facing version of this file.
- `docs/self-hosted-identity.md` — how clients sign in against a self-hosted
  IdP: what was proven, verified file:line references, what is left (PKCE,
  desktop/Android) and the traps already fallen into once.

The NixOS configuration consumes this flake as an input and re-exports its
packages (`modules/packages/logseq.nix` there), but not its checks: its
`nix flake check` has no business building an Android SDK.

## Resources

- Upstream source: the locked `logseq-src`, e.g.
  `nix eval --raw --impure --expr '(builtins.getFlake "path:'$PWD'").inputs.logseq-src.outPath'`.
  File:line references in the docs are from 2.0.1 and drift with nightly.
- This repository is **SHA-256**, like all of the owner's repos, and that
  shapes how it is consumed. Nix 2.34 cannot fetch a SHA-256 repo as a flake
  input at all: the git fetcher fails ("mismatched algorithms: client sha1;
  server sha256"), and Forgejo's archive tarballs fail too, because Forgejo's
  lockable-tarball `Link` header carries the SHA-256 commit as `rev` and Nix
  rejects any `rev` that is not SHA-1. So the NixOS configuration includes this
  repo as a **git submodule** at `./logseq-flake` and keeps its
  `path:./logseq-flake` input, which reads files and never touches git objects.
  Bumping it there is `git submodule update --remote logseq-flake` plus a
  commit, not `nix flake update`. Revisit once Nix fetches SHA-256 repos.

## Notes / process

Use `nix build path:.#<target>` to verify progress, but treat a successful
build as necessary, not sufficient — every target above was also
runtime-smoke-tested (curl a server, grep a compiled bundle for an
override, serve static files and fetch them) because a build succeeding
only proves the derivation evaluates and compiles, not that the result
actually works or that a config override actually reached it.

Work in milestones. Each one ends with: verify (`nix build` + a runtime
check) → commit → update memory with what
was learned (insights, workarounds, dead ends — not just successes) →
re-read the whole `./` directory fresh and look for duplication or
complexity the next milestone's real requirements have made unnecessary,
and simplify before moving on. Don't defer the simplify step to "later" —
do it every time, while the context is still fresh. This loop already
caught one real duplication (three near-identical `fetchPnpmDeps` calls,
factored into `mkPnpmDeps`) and one accidental over-complication introduced
and reverted before it ever landed.

Document non-obvious parts via an inline comment (why, not what). Project
memory (queryable by a fresh session) has the full detail behind every
"done" claim above — this file is the map, not the territory.
