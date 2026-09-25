# Logseq built from source: the web app (static PWA bundle, no Electron).
#
# A strict subset of desktop.nix's build: same gulp/cljs/webpack pipeline via
# upstream's own `pnpm release-app` script, minus electron, keytar, the CLI
# bundle and `desktop:prepare-runtime-js`. Reuses the exact same FODs
# desktop.nix fetches (no new fetcher needed) via _common.nix. index.html
# references assets with relative paths (./js/..., ./css/...), so the output
# tree is servable as-is from any static-file root.
let
  # A plain callPackage function, so `.override { clientConfig = ...; }`
  # keeps working and the derivation stays usable from an overlay.
  package =
    {
      lib,
      callPackage,
      stdenv,
      nodejs,
      pnpmConfigHook,

      # Identity provider and sync/publish endpoints; see _common.nix's
      # defaultClientConfig for the keys. Any subset may be overridden.
      clientConfig ? { },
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
        pnpmDepsRoot
        pnpmDepsUi
        pnpmStoreHelper
        ;

      cfg = common.defaultClientConfig // clientConfig;
    in
    stdenv.mkDerivation {
      pname = "logseq-webapp";
      inherit version src;

      strictDeps = true;

      nativeBuildInputs = [
        nodejs
        pnpm
        pnpmConfigHook
        clojureWithDeps
        fakeGit
      ];

      pnpmDeps = pnpmDepsRoot;

      env = {
        CI = "1";
        LOGSEQ_REVISION = version;
        LOGSEQ_SENTRY_DSN = "";
        LOGSEQ_POSTHOG_TOKEN = "";
      };

      preConfigure = ''
        export HOME=$(mktemp -d)
        sed -i '/packageManager/d' package.json packages/ui/package.json
        ${common.applyClientConfig cfg}
        ${setupGitLibs}
        ${pnpmStoreHelper}
      '';

      preBuild = ''
        install_pnpm_store ${pnpmDepsUi} packages/ui
      '';

      buildPhase = ''
        runHook preBuild
        pnpm release-app
        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall

        mkdir -p $out/share/logseq-webapp
        cp -r static/. $out/share/logseq-webapp/

        # gulp's syncResourceFile copies the whole resources/ tree regardless of
        # build target, and cljs:release-app compiles db-worker-node alongside
        # the browser db-worker even though webpack-app-build never bundles it
        # (mirrors upstream's own pruneDesktopPackageFiles in gulpfile.js, for a
        # web target instead of a desktop one). None of this belongs in a static
        # web app: desktop packaging metadata, macOS entitlements, the
        # Capacitor mobile bundle, and the Node-only db-worker.
        rm -rf $out/share/logseq-webapp/{mobile,windows,docs,electron-builder.yml,forge.config.test.js,entitlements.plist,icons.edn,package.json,pnpm-lock.yaml,db-worker-node.js,db-worker-node.js.map}

        runHook postInstall
      '';

      meta = {
        description = "Privacy-first, open-source platform for knowledge management and collaboration (static web app)";
        homepage = "https://github.com/logseq/logseq";
        license = lib.licenses.agpl3Only;
      };
    };
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.logseq-webapp = pkgs.callPackage package { };
    };
}
