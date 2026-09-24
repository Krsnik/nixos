# Logseq Linux CLient

## Goal

I have packaged Logseq for Linux with Nix at ./modules/packages/

### Desktop client — done

1. It must be *pure*. (outputHash is unstable) — done: every dependency is
   a fetcher-shaped FOD (fetchFromGitHub/fetchPnpmDeps/fetchDeps), nothing
   hash-pins a compile.

1. It must have configurable identity provider (I want to switch to my
   self-hosted keycloak later) — done: `logseq.override { clientConfig =
   { ... }; }` patches `cognito_config.cljs`/`config.cljs` at build time.

1. I should to have overridable default sync and publish endpoints — done,
   same `clientConfig` mechanism (`syncWsUrl`, `syncHttpBase`,
   `publishApiBase`).

1. The app should perform as far as in our control. — addressed via the
   `--enable-features=VaapiVideoDecoder,VaapiVideoEncoder` wrapper flags.

1. Taskbar icon bug — fixed: `--class=Logseq` in the wrapper matches
   `StartupWMClass`.

1. `getExe` eval warning for the `clojure` package — resolved as a
   side effect of building the CLI from source (`ocamlPackages`
   derivations) instead of a hand-patched bundle; no `getExe` call on
   `clojure` remains that lacks `mainProgram`.

1. The Wayland/Vulkan ozone warning at startup is upstream Chromium
   noise, not a packaging bug — cosmetic, safe to ignore.

### Self-hosted stack — in progress

Extending the same packaging to the rest of the self-hostable stack, using
`./logseq-selfhost` (a third-party container-image project, no Nix — build
commands and env var conventions only) and `./logseq-nixos-module` (an
earlier, unfinished attempt at this exact task, same source repo) as
inspiration. Status:

- **Web app** (`packages.logseq-webapp`) — done.
- **Sync server** (`packages.logseq-sync`) — done, deps/db-sync's Node
  adapter (the documented self-host path), env-var configured.
- **Publish service** — deliberately not attempted: `deps/publish` is
  Cloudflare-Worker-only (no Node adapter, `wrangler.toml`-only config, no
  runtime env var override path). Packaging it means running a Workers
  runtime (workerd/miniflare) or writing a bespoke shim — a materially
  different, bigger problem than sync. Revisit only if asked.
- **Android app** (`packages.logseq-android`) — done as an *impure
  stepping stone* (explicit user choice): builds a real unsigned
  `app-release-unsigned.apk` via `pnpm gulp:buildMobile` → `cljs:release-
  mobile` → `webpack-mobile-build` → `cap sync android` → `./gradlew
  assembleRelease`, but the whole Gradle step is wrapped as one
  fixed-output derivation (no lockfile exists upstream to pin against the
  way `deps.edn`/`pnpm-lock.yaml` let every other target split
  fetch-then-build). Consequence: no `clientConfig` override for this
  target yet, and possible hash churn if the Gradle build isn't
  byte-reproducible (unverified). Purity follow-up (capture
  `~/.gradle/caches` as its own FOD, build `--offline` against it) is
  scoped but not started — see project memory for the two Nix+Gradle/AAPT2
  gotchas already solved (SDK license, AAPT2 "Daemon startup failed" via
  two independent patch points) so they aren't rediscovered.

This work happens in-tree under `./modules/packages/_logseq/`, structured
so it can later be lifted into its own flake (nixpkgs as its only real
input) with minimal changes — nothing under `_logseq/` reaches outside the
`pkgs.*` args `callPackage` hands it. For now it's verified with plain
`nix build path:.#<target>` inside this repo, not deployed: the live
production deployment at
`./modules/system/hosts/server/hypervisor/services/logseq.nix` (podman
`oci-containers` running `ghcr.io/yshalsager/logseq-selfhost-*` images) is
intentionally untouched by this work.

## Resources

The source code (for revision 2.0.1) can be found in ./logseq

## Notes

Use `nix build path:.#<target>` (`logseq`, `logseq-webapp`, `logseq-sync`,
...) to verify your progress — a runtime smoke test (run the binary, curl
it) catches things a successful build alone doesn't.

Work in milestones. Each one ends with: verify (`nix build` + a runtime
check where feasible) → commit on the `feature-logseq` branch → update
memory with what you learned (insights, workarounds, dead ends) → re-read
the whole `_logseq/` directory fresh and look for duplication or
complexity the next milestone's real requirements have made unnecessary,
and simplify before moving on. Don't defer the simplify step to "later" —
do it every time, while the context is still fresh.

Document non-obvious parts via an inline comment (why, not what).
