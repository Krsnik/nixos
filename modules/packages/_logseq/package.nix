# Logseq built from source: the Linux desktop client (electron).
#
# Three fixed-output derivations do the network fetching — clojureDeps (Maven),
# the pnpmDeps* set (npm), and cliBundle (opam/OCaml) — and the main derivation
# below wires them together offline. Anything overridable has to live outside
# those FODs; see applyCliConfig for why.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  writeShellScriptBin,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  pnpmConfigHook,
  clojure,
  nodejs,
  pnpm_10,
  git,
  cacert,
  electron_42,
  opam,
  dune_3,
  sqlite,
  python3,
  pkg-config,
  libsecret,

  # Identity provider and sync/publish endpoints; see defaultClientConfig below
  # for the keys. Any subset may be overridden.
  clientConfig ? { },
}:

let
  version = "2.0.1";
  rev = "26f6f7880b1ec894871a9ec2c03bb97b954b4cb0";

  pnpm = pnpm_10;

  src = fetchFromGitHub {
    owner = "logseq";
    repo = "logseq";
    inherit rev;
    hash = "sha256-egierIhPRm3J8NL1gAcAMvynzFTzoSzpeGN6m0aOSSI=";
  };

  # All git deps from the root deps.edn (superset of every subproject's deps).
  # Fetched deterministically and symlinked into GITLIBS so tools.deps finds
  # them without cloning. Lib names are the Clojure names from deps.edn.
  hsx-src = fetchFromGitHub {
    owner = "logseq";
    repo = "hsx";
    rev = "21615ffa2aa530cc830e3464b793a53ef4fdd18c";
    hash = "sha256-uzlqVCilfpyHgbKd1M+mP6u3+0eTUBKbeclCCQWQMYg=";
  };
  datascript-src = fetchFromGitHub {
    owner = "logseq";
    repo = "datascript";
    rev = "3f141af97b70e1f14c65eaa119acd822ebece37e";
    hash = "sha256-hFO/uUzO9hISSD5tEGkHhN56+GD6RtOUZGCNwWXlVCQ=";
  };
  cljs-time-src = fetchFromGitHub {
    owner = "logseq";
    repo = "cljs-time";
    rev = "5704fbf48d3478eedcf24d458c8964b3c2fd59a9";
    hash = "sha256-IApL+SEm7AhbTN7J/1KiAKTx7rd53hchRh3jmPQ412g=";
  };
  glogi-src = fetchFromGitHub {
    owner = "lambdaisland";
    repo = "glogi";
    rev = "30328a045141717aadbbb693465aed55f0904976";
    hash = "sha256-80hwqNABpeURdICwArbkdsBPTkDnGqXbqfk9JvyeTsU=";
  };
  logseq-schema-src = fetchFromGitHub {
    owner = "logseq";
    repo = "logseq-schema";
    rev = "6eeb51cd6d80bbffa0873c1e79790dc1f4ff68cf";
    hash = "sha256-ZFinS8+GGDx+JulwW1PGgN5Jo2wFc1P55IoMHMKrLG4=";
  };
  malli-src = fetchFromGitHub {
    owner = "metosin";
    repo = "malli";
    rev = "52ea58a36ff5172b38dfc526ca638afa7226a4a0";
    hash = "sha256-gIICk3ZXTYxsBOOl+49M9+a98z9rl0JXj1/2LEGiD74=";
  };
  cljc-fsrs-src = fetchFromGitHub {
    owner = "open-spaced-repetition";
    repo = "cljc-fsrs";
    rev = "eeef3520df664e51c3d0ba2031ec2ba071635442";
    hash = "sha256-C/SvcUTC9BS61T3XWJjolZFrYHwhu5vdrGtAsz1qePA=";
  };
  cljs-http-missionary-src = fetchFromGitHub {
    owner = "RCmerci";
    repo = "cljs-http-missionary";
    rev = "d61ce7e29186de021a2a453a8cee68efb5a88440";
    hash = "sha256-3L6R8LQxhqsm5gjGqMxUtROGg/QV1ikRFEgKYcrcKGM=";
  };
  clj-fractional-indexing-src = fetchFromGitHub {
    owner = "logseq";
    repo = "clj-fractional-indexing";
    rev = "1087f0fb18aa8e25ee3bbbb0db983b7a29bce270";
    hash = "sha256-H1pdNX+YbIpwd49L7/ku6YeXp0Jv6BmHZRQdRqopQwc=";
  };
  rfx-src = fetchFromGitHub {
    owner = "logseq";
    repo = "rfx";
    rev = "d37aaceb37fcaf969c5cd04646dfdb985d65d3c2";
    hash = "sha256-ZWxELDRFqdUC9JOVR1qkq9sZLlg/kAOYSxsSI9E9Xz0=";
  };

  # Pre-populate GITLIBS with fetchFromGitHub sources so clj doesn't need
  # network access. tools.gitlibs checks if $GITLIBS/libs/<lib-name>/<sha>/
  # exists and uses it directly if so.
  setupGitLibs = ''
    export GITLIBS=$(mktemp -d)
    mkdir -p "$GITLIBS/libs"
    link_gitlib() {
      local src="$1" libpath="$2" sha="$3"
      mkdir -p "$GITLIBS/libs/$libpath"
      ln -s "$src" "$GITLIBS/libs/$libpath/$sha"
    }
    link_gitlib ${hsx-src}                     io.factorhouse/hsx                        21615ffa2aa530cc830e3464b793a53ef4fdd18c
    link_gitlib ${datascript-src}               datascript/datascript                    3f141af97b70e1f14c65eaa119acd822ebece37e
    link_gitlib ${cljs-time-src}                com.andrewmcveigh/cljs-time              5704fbf48d3478eedcf24d458c8964b3c2fd59a9
    link_gitlib ${glogi-src}                    com.lambdaisland/glogi                   30328a045141717aadbbb693465aed55f0904976
    link_gitlib ${logseq-schema-src}            logseq/logseq-schema                    6eeb51cd6d80bbffa0873c1e79790dc1f4ff68cf
    link_gitlib ${malli-src}                    metosin/malli                            52ea58a36ff5172b38dfc526ca638afa7226a4a0
    link_gitlib ${cljc-fsrs-src}                io.github.open-spaced-repetition/cljc-fsrs  eeef3520df664e51c3d0ba2031ec2ba071635442
    link_gitlib ${clj-fractional-indexing-src}   logseq/clj-fractional-indexing          1087f0fb18aa8e25ee3bbbb0db983b7a29bce270
    link_gitlib ${rfx-src}                      io.github.logseq/rfx                     d37aaceb37fcaf969c5cd04646dfdb985d65d3c2
    link_gitlib ${cljs-http-missionary-src}      io.github.rcmerci/cljs-http-missionary   d61ce7e29186de021a2a453a8cee68efb5a88440
  '';

  # tools.gitlibs calls `git clone` to GITLIBS/_repos even when libs/<sha> is
  # already present (setupGitLibs); fakeGit makes those calls succeed (exit 0).
  # The app's revision string comes from LOGSEQ_REVISION env, not fakeGit.
  fakeGit = writeShellScriptBin "git" ''
    echo "${rev}@nixpkgs"
  '';

  # Fetcher-shaped helper for the dependency caches below. Like fetchPnpmDeps,
  # fetchCargoVendor and the rest of nixpkgs' *Deps fetchers, it takes the
  # expected `hash` as an argument and confines the network access to a
  # fixed-output derivation; everything else is passed straight to
  # mkDerivation. To refresh a hash, set it to lib.fakeHash and read the
  # expected value out of the resulting mismatch error.
  fetchDeps =
    { hash, ... }@args:
    stdenv.mkDerivation (
      removeAttrs args [ "hash" ]
      // {
        dontFixup = true;
        outputHash = hash;
        outputHashMode = "recursive";
        outputHashAlgo = "sha256";
      }
    );

  # FOD that downloads Maven deps for the root deps.edn. Uses setupGitLibs
  # so git deps come from fetchFromGitHub FODs, not network clones. Only
  # $out/maven is kept.
  clojureDeps = fetchDeps {
    name = "logseq-${version}-clojure-deps";
    hash = "sha256-1tAvCoeUB3cPD73fxUXmY8sND2fcItbl/HzhuFppG6I=";
    inherit src;

    nativeBuildInputs = [
      clojure
      git
      cacert
    ];

    buildPhase = ''
      export HOME=$(mktemp -d)
      ${setupGitLibs}
      mkdir -p $out/maven
      sed -i '/packageManager/d' package.json
      clj -Sdeps "{:mvn/local-repo \"$out/maven\"}" -P -M:cljs
      find $out/maven -type f \( \
        -name \*.lastUpdated \
        -o -name resolver-status.properties \
        -o -name _remote.repositories \) -delete
    '';
  };

  # Wrapper that routes clojure to the pre-fetched Maven repo.
  clojureWithDeps = writeShellScriptBin "clojure" ''
    exec ${lib.getExe' clojure "clojure"} -Sdeps '{:mvn/local-repo "${clojureDeps}/maven"}' "$@"
  '';

  # Root pnpm deps (for the main app build: gulp, cljs, webpack).
  pnpmDepsRoot = fetchPnpmDeps {
    pname = "logseq";
    inherit src pnpm;
    fetcherVersion = 4;
    hash = "sha256-4mcO6dm9H3pPryLqnw7K+zyVv86HGL+a2hnZNMwBxPo=";
  };

  # UI package pnpm deps (packages/ui).
  pnpmDepsUi = fetchPnpmDeps {
    pname = "logseq-ui";
    inherit src pnpm;
    fetcherVersion = 4;
    prePnpmInstall = "cd packages/ui";
    hash = "sha256-QDu6pz9/gGMo4eptxp9O0LCNQjxlWnNEvaJnvMb+HAE=";
  };

  # Upstream hardcodes its identity provider and sync/publish endpoints in the
  # sources. These are the upstream values; override any subset with
  # `logseq.override { clientConfig = { ... }; }` to point the client at a
  # self-hosted IdP (e.g. Keycloak) or sync server.
  defaultClientConfig = {
    cognitoClientId = "69cs1lgme7p8kbgld8n5kseii6";
    oauthDomain = "logseq-prod.auth.us-east-1.amazoncognito.com";
    apiDomain = "api.logseq.com";
    cognitoIdp = "https://cognito-idp.us-east-1.amazonaws.com/";
    userPoolId = "us-east-1_dtagLnju8";
    publishApiBase = "https://logseq.io";
    syncWsUrl = "wss://api.logseq.io/sync/%s";
    syncHttpBase = "https://api.logseq.io";
  };

  # Patch the ClojureScript sources; must run before the cljs compile.
  applyClientConfig = cfg: ''
    substituteInPlace deps/common/src/logseq/common/cognito_config.cljs \
      --replace-fail '"69cs1lgme7p8kbgld8n5kseii6"' '"${cfg.cognitoClientId}"' \
      --replace-fail '"logseq-prod.auth.us-east-1.amazoncognito.com"' '"${cfg.oauthDomain}"'
    substituteInPlace src/main/frontend/config.cljs \
      --replace-fail '"api.logseq.com"' '"${cfg.apiDomain}"' \
      --replace-fail '"https://cognito-idp.us-east-1.amazonaws.com/"' '"${cfg.cognitoIdp}"' \
      --replace-fail '"us-east-1_dtagLnju8"' '"${cfg.userPoolId}"' \
      --replace-fail '"https://logseq.io"' '"${cfg.publishApiBase}"' \
      --replace-fail '"wss://api.logseq.io/sync/%s"' '"${cfg.syncWsUrl}"' \
      --replace-fail '"https://api.logseq.io"' '"${cfg.syncHttpBase}"'
  '';

  # The bundled OCaml CLI carries its own copies of these
  # (cli/lib/{auth_state,cli_config}.ml). It is built as a fixed-output
  # derivation, which has to stay config-independent, so patch the string
  # literals in the emitted bundle instead of its sources. Matched without
  # surrounding quotes because melange/esbuild emits them as backticked
  # template literals; --replace-fail still catches a bundler change.
  applyCliConfig = cfg: file: ''
    substituteInPlace ${file} \
      --replace-fail '69cs1lgme7p8kbgld8n5kseii6' '${cfg.cognitoClientId}' \
      --replace-fail 'logseq-prod.auth.us-east-1.amazoncognito.com' '${cfg.oauthDomain}' \
      --replace-fail 'wss://api.logseq.io/sync/%s' '${cfg.syncWsUrl}' \
      --replace-fail 'https://api.logseq.io' '${cfg.syncHttpBase}'
  '';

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

  # Two subprojects below need their own offline pnpm install, so define the
  # dance once: fetchPnpmDeps v4 hands over a tarred store whose index ships
  # as SQL rather than a ready sqlite database. Build phases share one shell,
  # so the function is visible from preBuild and postBuild alike.
  pnpmStoreHelper = ''
    install_pnpm_store() {
      local deps="$1" dir="$2"
      shift 2
      local store
      store=$(mktemp -d)
      tar --zstd -xf "$deps/pnpm-store.tar.zst" -C "$store"
      chmod -R +w "$store"
      if [ -f "$store/v11/index.db.sql" ]; then
        sqlite3 "$store/v11/index.db" < "$store/v11/index.db.sql"
        rm "$store/v11/index.db.sql"
      fi
      (cd "$dir" \
        && pnpm config set store-dir "$store" \
        && pnpm install --offline --frozen-lockfile "$@")
    }
  '';

  # ponytail: unlike clojureDeps, this hash pins a *build* result and not just
  # downloads, so a toolchain change moves it even when no dependency did.
  # Upgrade path is to drop opam entirely and build the CLI as an ordinary
  # derivation: package melange-fetch, melange-fest and the four pinned repos
  # as buildDunePackage derivations. Blocked today because cli/dune-project
  # declares (lang dune 3.23) while nixpkgs ships dune 3.21.1.
  cliBundle = fetchDeps {
    name = "logseq-${version}-cli-bundle";
    hash = "sha256-aCQA8odMIxi60B+AdfqIo4FxJWknjEKVWrl0PvV1ocI=";
    inherit src;

    nativeBuildInputs = [
      opam
      dune_3
      nodejs
      pnpm
      git
      cacert
    ];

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
      install -Dm644 _build/default/dist/logseq-cli.js $out/logseq-cli.js
    '';
  };
in
stdenv.mkDerivation {
  pname = "logseq";
  inherit version src;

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
    ${pnpmStoreHelper}
  '';

  preBuild = ''
    install_pnpm_store ${pnpmDepsUi} packages/ui
  '';

  buildPhase = ''
    runHook preBuild

    pnpm gulp:build
    pnpm cljs:release-electron
    pnpm db-worker-node:bundle

    # install (not cp) so the copy is writable for the config patch below.
    install -m644 ${cliBundle}/logseq-cli.js static/logseq-cli.js
    ${applyCliConfig cfg "static/logseq-cli.js"}

    pnpm webpack-app-build
    pnpm desktop:prepare-runtime-js

    runHook postBuild
  '';

  postBuild = ''
    cp resources/package.json static/package.json
    cp resources/pnpm-lock.yaml static/pnpm-lock.yaml

    # --ignore-workspace: static/ is the standalone electron app, not a pnpm
    # workspace member. Without it pnpm hoists the deps up to the root.
    install_pnpm_store ${pnpmDepsStatic} static --ignore-scripts --ignore-workspace

    # keytar builds a native .node via node-gyp.
    export npm_config_nodedir=${electron.headers}
    (cd static && pnpm rebuild keytar --ignore-workspace)
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/logseq
    cp -r static/. $out/share/logseq/

    # Prune mobile/android/ios — desktop build doesn't need them
    # (mirrors upstream's pruneDesktopPackageFiles in gulpfile.js).
    rm -rf $out/share/logseq/{mobile,android,ios,dist}

    # node-gyp leaves Makefiles, *.mk, config.gypi and .deps beside the built
    # addon, all referencing build-time-only store paths; only keytar.node is
    # needed at runtime. node_modules/keytar symlinks into .pnpm, so fixing
    # the one real copy suffices. Globbed on version, and deliberately without
    # a `|| true`: a layout change should fail the build, not silently ship a
    # Logseq whose keychain access is gone.
    keytarBuild=$(echo $out/share/logseq/node_modules/.pnpm/keytar@*/node_modules/keytar/build)
    mv "$keytarBuild/Release/keytar.node" "$TMPDIR/keytar.node"
    rm -rf "$keytarBuild"
    install -Dm755 "$TMPDIR/keytar.node" "$keytarBuild/Release/keytar.node"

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
}
