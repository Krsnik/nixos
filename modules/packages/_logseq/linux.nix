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

  # Client config overrides (defaults match upstream)
  cognitoClientId ? "69cs1lgme7p8kbgld8n5kseii6",
  oauthDomain ? "logseq-prod.auth.us-east-1.amazoncognito.com",
  apiDomain ? "api.logseq.com",
  cognitoIdp ? "https://cognito-idp.us-east-1.amazonaws.com/",
  userPoolId ? "us-east-1_dtagLnju8",
  publishApiBase ? "https://logseq.io",
  syncWsUrl ? "wss://api.logseq.io/sync/%s",
  syncHttpBase ? "https://api.logseq.io",
  ...
}:

let
  electron = electron_42;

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

    buildPhase = ''
      export HOME=$(mktemp -d)
      cd cli
      sed -i '/packageManager/d' ../package.json
      pnpm install --frozen-lockfile --ignore-workspace
      opam init --disable-sandboxing --bare -y
      opam switch create . --deps-only --with-test -y
      eval $(opam env)
      dune build @bundle
    '';

    installPhase = ''
      mkdir -p $out
      cp _build/default/dist/logseq-cli.js $out/
      cp _build/default/dist/logseq-cli.js.map $out/ 2>/dev/null || true
    '';

    outputHash = "sha256-CQUzkDfTMCDcCNIG9ZU3fdDfURw+tg6gVwWv2d3OSc8=";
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
    ${applyClientConfig {
      inherit
        cognitoClientId
        oauthDomain
        apiDomain
        cognitoIdp
        userPoolId
        publishApiBase
        syncWsUrl
        syncHttpBase
        ;
    }}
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

    cp ${cliBundle}/logseq-cli.js static/logseq-cli.js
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

    makeWrapper ${lib.getExe electron} $out/bin/logseq \
      --add-flags $out/share/logseq \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3}}" \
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
