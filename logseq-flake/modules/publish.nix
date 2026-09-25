# Logseq built from source: the self-hostable publish service (deps/publish's
# Cloudflare Worker, run against wrangler's local workerd runtime instead of
# Cloudflare).
#
# Two things make this target unlike the client ones:
#
#   * No clientConfig. deps/publish's sources hold no endpoint literals at
#     all — every Cognito value and R2 credential is read off the worker's
#     `env` binding at request time (`aget env "COGNITO_ISSUER"` and friends in
#     src/logseq/publish/common.cljs and deps/common's authorization.cljs).
#     Upstream feeds those from wrangler.toml's [vars]; dropping that block and
#     letting CLOUDFLARE_INCLUDE_PROCESS_ENV hand the worker process.env makes
#     the config plain runtime env vars, exactly like sync.nix — so there is
#     nothing for a build-time patch to do here either, and this target takes
#     no clientConfig argument.
#   * It needs a Workers runtime, not Node: page metadata lives in a
#     SQLite-backed Durable Object and blobs in R2, and unlike deps/db-sync
#     there is no Node adapter to build instead. wrangler's local runtime
#     provides both bindings, which is also how the existing production
#     deployment runs the third-party image.
let
  # A plain callPackage function, so the derivation stays usable from an
  # ordinary overlay.
  package =
    {
      lib,
      stdenv,
      callPackage,
      coreutils,
      runtimeShell,
      nodejs,
      wrangler,
      sqlite,
      zstd,
    }:

    let
      common = callPackage ./_common.nix { };
      inherit (common)
        version
        src
        pnpm
        setupSources
        fakeGit
        clojureWithDeps
        mkPnpmDeps
        ;

      pnpmDepsPublish = mkPnpmDeps {
        pname = "logseq-publish";
        subdir = "deps/publish";
        hash = "sha256-TFIKbiDzNxjB1VM6DiQKFd1++gF82xUxMPpH/K0PZW0=";
      };
    in
    stdenv.mkDerivation {
      pname = "logseq-publish";
      inherit version src;

      strictDeps = true;

      nativeBuildInputs = [
        nodejs
        pnpm
        clojureWithDeps
        fakeGit
        sqlite
        zstd
      ];

      # wrangler resolves `main` relative to the config file and puts its own
      # esbuild scratch directory (.wrangler/tmp) beside it, so the config
      # cannot stay in the read-only store: link the payload into the data dir
      # and run from there. Written by Nix rather than makeWrapper because the
      # launcher has real work to do before exec.
      passAsFile = [ "launcher" ];
      launcher = ''
        #!${runtimeShell}
        set -eu
        export PATH=${lib.makeBinPath [ coreutils ]}

        : "''${PUBLISH_DATA_DIR:=/var/lib/logseq-publish}"
        : "''${PUBLISH_IP:=0.0.0.0}"
        : "''${PUBLISH_PORT:=8787}"

        share=${placeholder "out"}/share/logseq-publish
        mkdir -p "$PUBLISH_DATA_DIR/node_modules"
        ln -sfn "$share/dist" "$PUBLISH_DATA_DIR/dist"
        install -m644 "$share/wrangler.toml" "$PUBLISH_DATA_DIR/wrangler.toml"
        # A symlink farm rather than one symlink to the store directory:
        # miniflare caches its Request.cf placeholder in node_modules/.mf, so
        # node_modules itself has to be writable. dotglob because pnpm's own
        # symlinks point into .pnpm/ and .bin/.
        shopt -s dotglob
        ln -sfnt "$PUBLISH_DATA_DIR/node_modules" "$share"/node_modules/*
        shopt -u dotglob
        cd "$PUBLISH_DATA_DIR"

        export HOME="$PUBLISH_DATA_DIR"
        export WRANGLER_SEND_METRICS=false
        # This is what puts COGNITO_*/R2_* into the worker's `env` binding. It
        # exports the *whole* process environment, so give the service only the
        # variables it needs (the worker reads nothing else).
        export CLOUDFLARE_INCLUDE_PROCESS_ENV=true

        # Without internet, wrangler logs one `getaddrinfo ENOTFOUND
        # workers.cloudflare.com` at startup. That is it failing to fetch the
        # Request.cf placeholder, which it then substitutes a default for; the
        # worker serves fine. Not a real failure, and not worth a network hole.
        exec ${lib.getExe wrangler} dev \
          --config wrangler.toml \
          --ip "$PUBLISH_IP" \
          --port "$PUBLISH_PORT" \
          --persist-to state \
          "$@"
      '';

      preConfigure = setupSources {
        packageJsons = [
          "package.json"
          "deps/publish/package.json"
        ];
      };

      buildPhase = ''
        runHook preBuild

        install_pnpm_store ${pnpmDepsPublish} deps/publish --ignore-workspace

        (cd deps/publish && clojure -M:cljs release publish-worker)

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall

        # Everything from [vars] on in upstream's wrangler.toml is deploy
        # specific: its own Cognito pool, the staging/prod environments and the
        # logseq.io custom domain. The bindings and the DO migration above it
        # are what the worker actually needs, so keep those and drop the rest;
        # config arrives through the environment instead (see the header). The
        # grep is there to fail the build rather than silently ship upstream's
        # pool if that block ever moves.
        grep -q '^\[vars\]' deps/publish/worker/wrangler.toml
        sed -i '/^\[vars\]/,$d' deps/publish/worker/wrangler.toml

        mkdir -p $out/share/logseq-publish
        cp deps/publish/worker/wrangler.toml $out/share/logseq-publish/
        cp -r deps/publish/worker/dist $out/share/logseq-publish/dist
        cp -r deps/publish/node_modules $out/share/logseq-publish/node_modules

        install -Dm755 "$launcherPath" $out/bin/logseq-publish

        runHook postInstall
      '';

      meta = {
        description = "Self-hostable publish service for Logseq (deps/publish worker on wrangler's local runtime)";
        homepage = "https://github.com/logseq/logseq";
        license = lib.licenses.agpl3Only;
        platforms = lib.platforms.linux;
        mainProgram = "logseq-publish";
      };
    };
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.logseq-publish = pkgs.callPackage package { };
    };
}
