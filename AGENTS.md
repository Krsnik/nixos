# Logseq Linux Client + Self-Hosted Stack

## Goal

Package Logseq (the new DB-graph version, rev 2.0.1) for Linux with Nix at
`./logseq-flake/`, and extend that to a fully self-hostable stack: web
app, sync server, publish service, Android app — each with its own
identity provider (self-hosted Keycloak) and sync/publish endpoints
configurable at build time, so none of it is hardwired to upstream's
Cognito pool or `logseq.io`/`logseq.com`.

## Current state (2026-09-25)

All work lives in `./logseq-flake/`, a standalone flake with nixpkgs as its
only input, imported back into this configuration as the relative path input
`logseq` and re-exported by `./modules/packages/logseq.nix`. Every target
below is verified with `nix build path:.#<target>`, not just evaluated, and
by a check in `./logseq-flake/modules/checks.nix` (`nix flake check`):

|Check|What it proves|
|-|-|
|`sync`|VM: Keycloak realm + sync server. `/health` public, `/graphs` 401 without a token and **200 with one the local realm minted** — the self-hosted-IdP claim, proven|
|`webapp`|VM: nginx serves the bundle, the app entry point loads|
|`desktop`|Launcher executable, bundled CLI runs, `StartupWMClass` matches the wrapper's `--class`, both the cljs and OCaml halves carry the configured endpoints|
|`android`|The APK is a real APK and its bundled JS carries the configured endpoints|

|Target|Package|Status|`clientConfig` override|
|-|-|-|-|
|Desktop (Electron)|`packages.logseq`|done|yes, free (`.override { clientConfig = {...}; }`)|
|Web app (static PWA)|`packages.logseq-webapp`|done|yes, free — **verified end-to-end** by grepping the compiled bundle for an overridden `apiDomain`|
|Sync server|`packages.logseq-sync`|done|n/a — config is already runtime env vars, not build-time patching|
|Android app|`packages.logseq-android`|done, *impure stepping stone*|yes, but **also requires overriding `hash`** (see below)|
|Publish service|*(not packaged)*|next up|n/a yet|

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
  standard FOD-override dance, not a new mechanism; see
  `nix-fod-config-independence` in project memory for why).
- The build may need an occasional hash bump if a rebuild isn't
  byte-identical — unverified either way; Gradle/AGP output is a much less
  understood reproducibility case than the cljs Closure-renaming one.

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

### Publish service — not packaged, next up

`deps/publish` is **Cloudflare-Worker-only**: no Node adapter exists (only
`db-sync` has one), and its config lives in `worker/wrangler.toml`'s
`[vars]` blocks per environment, not `process.env` — there is no runtime
override path the way `node/config.cljs` gives the sync server. The
user has decided to **build it for real** (not deferred) as the next
piece of work. Because there's no env-var config path, making it
configurable will need the same **build-time `clientConfig` patching**
mechanism the client targets use (`applyClientConfig`-shaped), not a
runtime-env-var approach like sync's.

Concretely, next session should:

1. Decide how to actually *run* the compiled worker bundle outside
   Cloudflare: either a Workers-compatible runtime (`workerd`/`miniflare`)
   or a bespoke Node HTTP shim in front of it. The existing production
   deployment (`./modules/system/hosts/server/hypervisor/services/ logseq.nix`) already runs `ghcr.io/yshalsager/logseq-selfhost-publish`
   via `wrangler`'s local runtime inside a container — read that
   deployment first, it's the reference for what a from-source package
   needs to reproduce (including the `R2_*`/`CLOUDFLARE_INCLUDE_PROCESS_ENV`
   local-signing env vars it sets).
1. Find and patch every hardcoded Cognito/endpoint literal in
   `deps/publish`'s sources at build time (mirror `applyClientConfig`'s
   shape in `modules/_common.nix`, extended or reused as appropriate — check first
   whether `deps/publish`'s own sources import
   `deps/common/src/logseq/common/cognito_config.cljs`, in which case
   `applyClientConfig` may already cover part of it "for free").
1. Its own `deps.edn`/`package.json` need the same fetch-then-build FOD
   treatment `sync.nix` established (own `mkPnpmDeps` call, own Maven
   coordinate check against the shared `clojureDeps` cache per the pattern
   in `modules/_common.nix`'s `clojureDeps` comment) — research already confirmed
   its Maven deps (`io.factorhouse/hsx`, `funcool/promesa`,
   `hiccups/hiccups`) are already covered by the root `clojureDeps` cache,
   so likely only a `pnpm`-side fetch is needed, not another Maven pass.

## Planned final step: container images + docker/podman compose

Once the publish service is packaged, containerize **webapp + sync +
publish** (not desktop or Android — neither is a deployable service) with
a `docker-compose.yml` (podman-compatible), so the whole self-hosted stack
can be stood up with one command outside of NixOS. Concretely:

- Build container images with `pkgs.dockerTools.buildLayeredImage` (or
  `buildImage`) per target, reusing the same packages above as the image's
  `contents` — no separate Dockerfile-based rebuild of the app.
- `clientConfig` (identity provider, sync/publish endpoints) should be
  supplied as **build-time image args** for webapp (and publish, once its
  own build-time patching exists), since that's how the mechanism already
  works everywhere except sync — don't invent a second, runtime-only
  config path just for containers.
- Sync's existing env vars (`DB_SYNC_*`, `COGNITO_*`) map directly to
  compose `environment:` entries — no new mechanism needed there.
- Look at the existing production deployment's oci-containers config
  (`./modules/system/hosts/server/hypervisor/services/logseq.nix`) for the
  concrete env var / port / volume shape already proven to work with the
  third-party `logseq-selfhost` images, and match it where sensible so the
  compose file is a drop-in alternative, not a redesign.

This has **not been started** — it's recorded here so a fresh session
picks it up with the right shape in mind instead of re-deriving it.

## Boundaries (intentionally not touched)

- The live production deployment
  (`./modules/system/hosts/server/hypervisor/services/logseq.nix` — podman
  `oci-containers` running `ghcr.io/yshalsager/logseq-selfhost-*` images,
  domains `notes.krsnik.at`/`sync.notes.krsnik.at`/`blog.krsnik.at`) is
  **not** touched by any of this work and shouldn't be, without being
  asked explicitly — it's a running service with real data.
- No NixOS service module with options (`services.logseq.*`) exists for any
  of these packages. `./logseq-flake/examples/keycloak.nix` has a plain
  systemd unit for the sync server and `modules/checks.nix` an nginx vhost for the
  web app, but those are copyable example config, not an interface — write
  a module when there is a second consumer, not before.

## Architecture

Everything lives in `./logseq-flake/`, its own flake with nixpkgs as its
only input — nothing in it reaches outside the `pkgs.*` args `callPackage`
hands it, so it can be moved to its own repository as-is. The move was
verified derivation-for-derivation: all four `drvPath`s were byte-identical
before and after.

- `modules/_common.nix` — shared FODs/helpers, returns a plain attrset (not a
  derivation): `src`, git-lib sources + `setupGitLibs`, `fakeGit`,
  `fetchDeps` (the fetcher-shaped Maven-FOD helper), `clojureDeps`
  (covers root **and** `deps/db-sync`'s Maven deps in one shared cache —
  see the comment there before adding a new Maven FOD for anything),
  `pnpmDepsRoot`/`pnpmDepsUi`, `mkPnpmDeps` (helper for any standalone
  `--ignore-workspace` pnpm subproject — three real call sites already),
  `pnpmStoreHelper`, `defaultClientConfig`/`applyClientConfig`.
- `modules/desktop.nix` — the Electron client; everything genuinely desktop-only
  (OCaml/melange CLI toolchain, keytar, the desktop item) lives here.
- `modules/webapp.nix` — static web bundle, a strict subset of desktop's pipeline.
- `modules/sync.nix` — the sync server; env-var config, own pnpm/Maven fetches.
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
- `modules/checks.nix` — one check per target, reading `config.packages`
  from the same `perSystem`; the two servers get NixOS VM tests
  (`pkgs.testers.runNixOSTest`), the desktop app and the APK get plain
  `runCommand` derivations, because neither has a port to knock on.
- `examples/keycloak.nix` + `examples/logseq-realm.json` — a copyable
  self-hosted-IdP deployment that `modules/checks.nix` boots verbatim, so the
  example cannot rot. Read its comments before adapting the realm.
- `README.md` — the outward-facing version of this file.

Outside the flake, `./modules/packages/logseq.nix` re-exports
`inputs.logseq.packages.<system>` so `nix build path:.#logseq` keeps
working. Its checks are deliberately *not* re-exported: `nix flake check`
on this configuration has no business building an Android SDK.

## Resources

- Logseq source (rev 2.0.1): `./logseq`
- `./logseq-selfhost` — third-party container-image project (build
  commands and env var conventions only, no Nix; not authoritative for
  anything Nix-shaped)
- `./logseq-nixos-module` — an earlier, unfinished attempt at this exact
  task. Its FOD hashes matched the real package's exactly where compared
  (safe to trust as already-verified values), but its code patterns have
  since been superseded — see `logseq-package-split` in project memory for
  specifics before reusing anything from it.

## Notes / process

Use `nix build path:.#<target>` to verify progress, but treat a successful
build as necessary, not sufficient — every target above was also
runtime-smoke-tested (curl a server, grep a compiled bundle for an
override, serve static files and fetch them) because a build succeeding
only proves the derivation evaluates and compiles, not that the result
actually works or that a config override actually reached it.

Work in milestones. Each one ends with: verify (`nix build` + a runtime
check) → commit on the `feature-logseq` branch → update memory with what
was learned (insights, workarounds, dead ends — not just successes) →
re-read the whole `./logseq-flake/` directory fresh and look for duplication or
complexity the next milestone's real requirements have made unnecessary,
and simplify before moving on. Don't defer the simplify step to "later" —
do it every time, while the context is still fresh. This loop already
caught one real duplication (three near-identical `fetchPnpmDeps` calls,
factored into `mkPnpmDeps`) and one accidental over-complication introduced
and reverted before it ever landed.

Document non-obvious parts via an inline comment (why, not what). Project
memory (queryable by a fresh session) has the full detail behind every
"done" claim above — this file is the map, not the territory.
