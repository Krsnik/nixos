# Logseq built from source: the self-hostable sync server (deps/db-sync's
# plain-Node adapter, not the Cloudflare Worker build deployed upstream).
#
# Unlike the client targets, identity-provider/sync config here is already
# runtime env vars (COGNITO_ISSUER, COGNITO_CLIENT_ID, COGNITO_JWKS_URL, ...)
# read by deps/db-sync/src/logseq/db_sync/node/config.cljs — no source
# patching needed, so this target takes no clientConfig argument. Reuses
# _common.nix's src/clojureDeps/setupGitLibs; deps/db-sync has its own
# package.json + pnpm-lock.yaml (own fetchPnpmDeps pass) but needs no
# separate Maven FOD — see the comment on clojureDeps in _common.nix for why.
let
  # A plain callPackage function, so `.override { clientConfig = ...; }`
  # keeps working and the derivation stays usable from an overlay.
  package =
    {
      lib,
      stdenv,
      callPackage,
      fetchzip,
      makeWrapper,
      nodejs,
      sqlite,
      zstd,
      python3,
    }:

    let
      common = callPackage ./_common.nix { };
      inherit (common)
        version
        src
        pnpm
        setupGitLibs
        fakeGit
        clojureWithDeps
        mkPnpmDeps
        pnpmStoreHelper
        ;

      pnpmDepsSync = mkPnpmDeps {
        pname = "logseq-sync";
        subdir = "deps/db-sync";
        hash = "sha256-tyufXJGTP8n3NaaiVBSeNZOyZLeyuiIqSTUBRonthxA=";
      };

      # nixpkgs' fetchPnpmDeps silently drops this one package from the fetched
      # store on every attempt (reproduced across independent fetches; mldoc
      # itself resolves and downloads fine with a plain `npm view`/install, and
      # nothing about its package.json or the lockfile entry is unusual — os/cpu
      # unrestricted, plain registry resolution). node-adapter.js requires it at
      # module load, so its absence is a hard crash, not a missing feature.
      # ponytail: single-package fetchzip splice instead of root-causing
      # fetchPnpmDeps' fetch gap; drop this if a future fetchPnpmDeps/pnpm
      # bump stops reproducing it.
      mldocSrc = fetchzip {
        url = "https://registry.npmjs.org/mldoc/-/mldoc-1.5.9.tgz";
        hash = "sha256-KOR8ayGXLCbYvmiRucHTleUvia6GXVa9f921AQwd8Ug=";
      };
    in
    stdenv.mkDerivation {
      pname = "logseq-sync";
      inherit version src;

      strictDeps = true;

      nativeBuildInputs = [
        nodejs
        pnpm
        clojureWithDeps
        fakeGit
        makeWrapper
        sqlite
        zstd
        python3
      ];

      preConfigure = ''
        export HOME=$(mktemp -d)
        # pnpm resolves the corepack `packageManager` pin from the workspace
        # root's package.json (pnpm-workspace.yaml marks the repo root as that),
        # not just deps/db-sync's own — strip both or it tries to fetch pnpm
        # itself over the network.
        sed -i '/packageManager/d' package.json deps/db-sync/package.json
        ${setupGitLibs}
        ${pnpmStoreHelper}
      '';

      buildPhase = ''
        runHook preBuild

        # better-sqlite3 builds a native addon via node-gyp; without this it
        # tries to download Node headers matching the running Node's version
        # from nodejs.org. nixpkgs' nodejs ships those headers itself.
        export npm_config_nodedir=${nodejs}
        install_pnpm_store ${pnpmDepsSync} deps/db-sync --ignore-workspace

        mkdir -p deps/db-sync/node_modules/.pnpm/mldoc@1.5.9/node_modules
        cp -r ${mldocSrc} deps/db-sync/node_modules/.pnpm/mldoc@1.5.9/node_modules/mldoc
        chmod -R u+w deps/db-sync/node_modules/.pnpm/mldoc@1.5.9/node_modules/mldoc
        ln -sfn .pnpm/mldoc@1.5.9/node_modules/mldoc deps/db-sync/node_modules/mldoc

        (cd deps/db-sync && clojure -M:cljs release db-sync-node)

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall

        mkdir -p $out/share/logseq-sync
        cp -r deps/db-sync/worker/dist $out/share/logseq-sync/dist
        cp -r deps/db-sync/node_modules $out/share/logseq-sync/node_modules

        makeWrapper ${lib.getExe' nodejs "node"} $out/bin/logseq-sync \
          --add-flags "$out/share/logseq-sync/dist/node-adapter.js" \
          --set-default DB_SYNC_DATA_DIR /var/lib/logseq-sync \
          --set-default DB_SYNC_STORAGE_DRIVER sqlite \
          --set-default DB_SYNC_ASSETS_DRIVER filesystem

        runHook postInstall
      '';

      meta = {
        description = "Self-hostable sync server for Logseq (deps/db-sync Node adapter)";
        homepage = "https://github.com/logseq/logseq";
        license = lib.licenses.agpl3Only;
        platforms = lib.platforms.linux;
        mainProgram = "logseq-sync";
      };
    };
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.logseq-sync = pkgs.callPackage package { };
    };
}
