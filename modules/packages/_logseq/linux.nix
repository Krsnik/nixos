# From-source Linux desktop client (electron). Primary target.
# Uses shared FODs from common.nix; adds cliBundle, keytar, electron wrapper.
{
  lib,
  stdenv,
  fetchPnpmDeps,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  pnpmConfigHook,
  nodejs,
  git,
  electron_42,
  opam,
  dune_3,
  sqlite,
  cacert,
  python3,
  pkg-config,
  libsecret,

  # From common.nix
  version,
  src,
  pnpm,
  setupGitLibs,
  fakeGit,
  clojureWithDeps,
  pnpmDepsRoot,
  pnpmDepsUi,
  applyClientConfig,
  applyCliConfig,
  defaultClientConfig,

  # Identity provider and sync/publish endpoints; see defaultClientConfig
  # in common.nix for the keys. Any subset may be overridden.
  clientConfig ? { },

  ...
}:

let
  cfg = defaultClientConfig // clientConfig;
  electron = electron_42;

  # cliBundle's outputHash was observed to drift between builds because
  # `opam switch create` resolves against (a) opam's default repository,
  # a live index, and (b) cli/logseq-cli.opam's `pin-depends`, which point
  # at `#main` (floating branch tips) on these 4 repos. Pinning both to
  # fixed commits (same trick upstream already uses for pin-depends, just
  # with an exact sha instead of a branch name) makes the FOD reproducible.
  # Bump by re-running `git ls-remote <repo> main`/`HEAD` if deps need updating.
  opamRepositoryRev = "60c250618f1238060411c5b94accc9688c20c6ea"; # ocaml/opam-repository
  melangeEdnRev = "3cb79f278e972388a0a2b2ea1caec7a008a0b956";
  melangeTransitRev = "950a5786e343f893a6e0396819383db341d5aa97";
  humanizeRev = "747879af704dff4dd1897bc0f9a53a361071371c";
  rrbvecRev = "dd5ce904f91d53235b5136f7a771f3f074c3971d";

  # Static (electron app) pnpm deps — --ignore-workspace because resources/
  # is the standalone electron app, not a workspace member.
  pnpmDepsStatic = fetchPnpmDeps {
    pname = "logseq-static";
    inherit src pnpm;
    fetcherVersion = 4;
    prePnpmInstall = "cd resources";
    pnpmInstallFlags = [ "--ignore-workspace" ];
    hash = "sha256-V3oZwNPO2eBbKgBB9T/T65qLSrJ0Z9vrqGM9YpQXxqw=";
  };

  # OCaml CLI bundle (desktop-only FOD).
  cliBundle = stdenv.mkDerivation {
    name = "logseq-${version}-cli-bundle";
    inherit src;

    nativeBuildInputs = [
      opam
      dune_3
      nodejs
      pnpm
      git
      cacert
    ];
    impureEnvVars = lib.fetchers.proxyImpureEnvVars;

    # cli/vite.config.mjs otherwise stamps the bundle with `new
    # Date().toISOString()`, changing outputHash on every build; it already
    # reads these two env vars as overrides, so just pin them.
    env = {
      LOGSEQ_BUILD_TIME = "1970-01-01T00:00:00.000Z";
      LOGSEQ_REVISION = version;
    };

    buildPhase = ''
      export HOME=$(mktemp -d)
      cd cli
      sed -i '/packageManager/d' ../package.json
      pnpm install --frozen-lockfile --ignore-workspace
      opam init --disable-sandboxing --bare -y default \
        "git+https://github.com/ocaml/opam-repository.git#${opamRepositoryRev}"
      substituteInPlace logseq-cli.opam logseq-cli.opam.template \
        --replace-fail 'RCmerci/melange-edn.git#main' 'RCmerci/melange-edn.git#${melangeEdnRev}' \
        --replace-fail 'RCmerci/melange-transit.git#main' 'RCmerci/melange-transit.git#${melangeTransitRev}' \
        --replace-fail 'rcmerci/humanize.git#main' 'rcmerci/humanize.git#${humanizeRev}' \
        --replace-fail 'RCmerci/rrbvec.git#main' 'RCmerci/rrbvec.git#${rrbvecRev}'
      opam switch create . --deps-only --with-test -y
      eval $(opam env)
      dune build @bundle
    '';

    installPhase = ''
      mkdir -p $out
      cp _build/default/dist/logseq-cli.js $out/
      cp _build/default/dist/logseq-cli.js.map $out/ 2>/dev/null || true
    '';

    outputHash = "sha256-aCQA8odMIxi60B+AdfqIo4FxJWknjEKVWrl0PvV1ocI=";
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "logseq";
  inherit version;

  inherit src;

  strictDeps = true;

  nativeBuildInputs = [
    nodejs
    pnpm
    pnpmConfigHook
    clojureWithDeps
    fakeGit
    makeWrapper
    copyDesktopItems
    sqlite
    python3
    pkg-config
  ];

  buildInputs = [ libsecret ];

  pnpmDeps = pnpmDepsRoot;

  env = {
    ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
    CI = "1";
    LOGSEQ_REVISION = version;
    LOGSEQ_SENTRY_DSN = "";
    LOGSEQ_POSTHOG_TOKEN = "";
  };

  preConfigure = ''
    export HOME=$(mktemp -d)
    sed -i '/packageManager/d' package.json packages/ui/package.json resources/package.json
    ${applyClientConfig cfg}
    ${setupGitLibs}
  '';

  preBuild = ''
    STORE_UI=$(mktemp -d)
    tar --zstd -xf ${pnpmDepsUi}/pnpm-store.tar.zst -C "$STORE_UI"
    chmod -R +w "$STORE_UI"
    if [ -f "$STORE_UI/v11/index.db.sql" ]; then
      sqlite3 "$STORE_UI/v11/index.db" < "$STORE_UI/v11/index.db.sql"
      rm "$STORE_UI/v11/index.db.sql"
    fi
    (cd packages/ui && \
      pnpm config set store-dir "$STORE_UI" && \
      pnpm install --offline --frozen-lockfile)
  '';

  buildPhase = ''
    runHook preBuild

    pnpm gulp:build
    pnpm cljs:release-electron
    pnpm db-worker-node:bundle

    # install (not cp) so the copy is writable for the config patch below.
    install -m644 ${cliBundle}/logseq-cli.js static/logseq-cli.js
    ${applyCliConfig cfg "static/logseq-cli.js"}
    cp ${cliBundle}/logseq-cli.js.map static/logseq-cli.js.map 2>/dev/null || true

    pnpm webpack-app-build
    pnpm desktop:prepare-runtime-js

    runHook postBuild
  '';

  postBuild = ''
    cp resources/package.json static/package.json
    cp resources/pnpm-lock.yaml static/pnpm-lock.yaml

    STORE_STATIC=$(mktemp -d)
    tar --zstd -xf ${pnpmDepsStatic}/pnpm-store.tar.zst -C "$STORE_STATIC"
    chmod -R +w "$STORE_STATIC"
    if [ -f "$STORE_STATIC/v11/index.db.sql" ]; then
      sqlite3 "$STORE_STATIC/v11/index.db" < "$STORE_STATIC/v11/index.db.sql"
      rm "$STORE_STATIC/v11/index.db.sql"
    fi
    # --ignore-workspace: static/ is the standalone electron app, not a
    # pnpm workspace member. Without this pnpm hoists deps to the root.
    (cd static && pnpm config set store-dir "$STORE_STATIC" && pnpm install --offline --frozen-lockfile --ignore-scripts --ignore-workspace)

    export npm_config_nodedir=${electron.headers}
    # keytar builds a native .node via node-gyp.
    # --ignore-workspace: same reason as the install above.
    (cd static && pnpm rebuild keytar --ignore-workspace)
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/logseq
    cp -r static/. $out/share/logseq/

    # Prune mobile/android/ios — desktop build doesn't need them
    # (mirrors upstream's pruneDesktopPackageFiles in gulpfile.js).
    rm -rf $out/share/logseq/{mobile,android,ios,dist}

    # Drop keytar's intermediate build artifacts (Makefiles, .mk, config.gypi,
    # .deps). They reference build-time-only store paths. Keep only keytar.node.
    # node_modules/keytar is a symlink to the .pnpm copy, so one fix suffices.
    find $out/share/logseq/node_modules -path '*/keytar/build' -type d \
      -exec rm -rf {} + 2>/dev/null || true
    mkdir -p $out/share/logseq/node_modules/.pnpm/keytar@7.9.0/node_modules/keytar/build/Release
    cp -a static/node_modules/.pnpm/keytar@7.9.0/node_modules/keytar/build/Release/keytar.node \
      $out/share/logseq/node_modules/.pnpm/keytar@7.9.0/node_modules/keytar/build/Release/ 2>/dev/null || true

    install -Dm644 static/icons/logseq.png \
      "$out/share/icons/hicolor/512x512/apps/logseq.png"

    # --class: --inherit-argv0 makes Electron's argv0 (and thus its default
    # WM_CLASS) "logseq" (the wrapper's lowercase basename), but the .desktop
    # file below declares StartupWMClass "Logseq" (capitalized, matching
    # upstream's productName). That mismatch is why the icon shows in the
    # app picker (reads the .desktop file directly) but not in the taskbar
    # (groups windows by live WM_CLASS). Forcing --class here makes them match.
    # Both --enable-features uses are merged into one flag: Chromium only
    # keeps the last --enable-features switch it sees, so a separate
    # Wayland-only --enable-features would silently clobber the VAAPI one.
    makeWrapper ${lib.getExe electron} $out/bin/logseq \
      --add-flags $out/share/logseq \
      --add-flags "--class=Logseq --enable-features=VaapiVideoDecoder,VaapiVideoEncoder\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+,WaylandWindowDecorations}}" \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-wayland-ime=true --wayland-text-input-version=3}}" \
      --set-default LOCAL_GIT_DIRECTORY ${git} \
      --inherit-argv0

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "Logseq";
      desktopName = "Logseq";
      exec = "logseq %U";
      terminal = false;
      icon = "logseq";
      startupWMClass = "Logseq";
      comment = "A privacy-first, open-source platform for knowledge management and collaboration.";
      mimeTypes = [ "x-scheme-handler/logseq" ];
      categories = [ "Utility" ];
    })
  ];

  meta = {
    description = "Privacy-first, open-source platform for knowledge management and collaboration";
    homepage = "https://github.com/logseq/logseq";
    license = lib.licenses.agpl3Only;
    platforms = electron.meta.platforms;
    mainProgram = "logseq";
  };
})
