# Logseq built from source: the Linux desktop client (electron).
#
# Every dependency is pinned by a hash on a fetcher: fetchFromGitHub for the
# sources, fetchPnpmDeps for npm, and fetchDeps — the local fetcher-shaped
# helper below — for the Maven repository that tools.deps would otherwise
# resolve over the network. Nothing here hash-pins a compile: the OCaml CLI is
# built from ordinary buildDunePackage libraries, and the main derivation wires
# the lot together offline. Config that must stay overridable cannot live
# inside a fixed-output derivation; see applyCliConfig for what that costs.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  fetchurl,
  ocamlPackages,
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
  sqlite,
  python3,
  pkg-config,
  zstd,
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

  # Fetcher-shaped helper for the Maven cache below. Like fetchPnpmDeps,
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

  # Three subprojects below need their own offline pnpm install, so define the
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
  # --- OCaml toolchain for the CLI -----------------------------------------
  #
  # cli/dune-project declares (lang dune 3.23), and humanize and rrbvec both
  # require dune >= 3.23, while nixpkgs ships 3.21.1. Override the version
  # inside an ocamlPackages scope rather than beside it, so melange and every
  # library below are compiled against the same dune as the CLI itself.
  ocamlPkgs = ocamlPackages.overrideScope (
    _final: prev: {
      dune_3 = prev.dune_3.overrideAttrs (_: rec {
        version = "3.23.0";
        src = fetchurl {
          url = "https://github.com/ocaml/dune/releases/download/${version}/dune-${version}.tbz";
          hash = "sha256-6SmH/+S8eVaxiyJRsPmETVXfo4cDXOYKPw/VrE4mF9Q=";
        };
      });
    }
  );

  # The CLI's dependencies that nixpkgs does not carry. Upstream reaches these
  # through opam `pin-depends` on floating `#main` branches; here each one is
  # an ordinary fetchFromGitHub at a fixed revision, so the pins live in the
  # same place as every other source hash in this file. melange-edn and
  # melange-transit each publish several opam packages from one repository,
  # and buildDunePackage builds `-p ${pname}`, so they appear twice.
  # Shared shape for the seven libraries below. melc is a build-time binary and
  # buildDunePackage sets strictDeps, so melange has to be in nativeBuildInputs
  # and not only propagated — the same shape nixpkgs uses for melange-json.
  # Their test suites want alcotest/qcheck/bechamel, which @bundle does not.
  mkOcamlLib =
    args:
    ocamlPkgs.buildDunePackage (
      {
        nativeBuildInputs = [ ocamlPkgs.melange ];
        doCheck = false;
      }
      // args
    );

  melange-edn-src = fetchFromGitHub {
    owner = "RCmerci";
    repo = "melange-edn";
    rev = "3cb79f278e972388a0a2b2ea1caec7a008a0b956";
    hash = "sha256-mdkjo4csQrQw0uTYaQ2gjlGp2kHSjN3PL4ljFDDTwQ8=";
  };
  melange-transit-src = fetchFromGitHub {
    owner = "RCmerci";
    repo = "melange-transit";
    rev = "950a5786e343f893a6e0396819383db341d5aa97";
    hash = "sha256-n+K7XtNNjVJ5+gvt4y2yP9f5iyYldM60dT/qXyhp4Pg=";
  };

  melange-edn-core = mkOcamlLib {
    pname = "melange-edn-core";
    version = "0.5.0";
    src = melange-edn-src;
  };
  melange-edn-melange = mkOcamlLib {
    pname = "melange-edn-melange";
    version = "0.5.0";
    src = melange-edn-src;
    propagatedBuildInputs = [
      ocamlPkgs.melange
      melange-edn-core
    ];
  };
  melange-transit-core = mkOcamlLib {
    pname = "melange-transit-core";
    version = "0.1.0";
    src = melange-transit-src;
  };
  melange-transit-melange = mkOcamlLib {
    pname = "melange-transit-melange";
    version = "0.1.0";
    src = melange-transit-src;
    propagatedBuildInputs = [
      ocamlPkgs.melange
      melange-transit-core
      melange-edn-melange
    ];
  };
  humanize = mkOcamlLib {
    pname = "humanize";
    version = "0-unstable-2025-06-05";
    src = fetchFromGitHub {
      owner = "rcmerci";
      repo = "humanize";
      rev = "747879af704dff4dd1897bc0f9a53a361071371c";
      hash = "sha256-NalrZxGlcMAIAjX6x7fFLJFZKEcr8E3R83iM87TfyyE=";
    };
    propagatedBuildInputs = [ ocamlPkgs.melange ];
  };
  rrbvec = mkOcamlLib {
    pname = "rrbvec";
    version = "0-unstable-2026-06-11";
    src = fetchFromGitHub {
      owner = "RCmerci";
      repo = "rrbvec";
      rev = "dd5ce904f91d53235b5136f7a771f3f074c3971d";
      hash = "sha256-zYT7cMMWJivVSB6H/vUDnaajvUOYddh0MF2Zu/wIGq0=";
    };
    propagatedBuildInputs = [
      ocamlPkgs.melange
      ocamlPkgs.js_of_ocaml
    ];
  };
  melange-fetch = mkOcamlLib {
    pname = "melange-fetch";
    version = "0-unstable-2026-06-28";
    src = fetchFromGitHub {
      owner = "melange-community";
      repo = "melange-fetch";
      rev = "0ec5e4b11cfd76171ac98661097f0bbd753e2973";
      hash = "sha256-Wls6sxDaA3hFetBN6+kVC2lp7Hpg9OGeev02eHBAIe4=";
    };
    propagatedBuildInputs = [ ocamlPkgs.melange ];
  };

  # vite does the final bundling, driven by the @bundle rule in cli/dist/dune,
  # so the CLI needs its own node_modules alongside the OCaml libraries.
  pnpmDepsCli = fetchPnpmDeps {
    pname = "logseq-cli";
    inherit src pnpm;
    fetcherVersion = 4;
    prePnpmInstall = "cd cli";
    pnpmInstallFlags = [ "--ignore-workspace" ];
    hash = "sha256-fZBXOtG6b/oa9JNvj8/gY72xDzGG26O7LQmwvsWeEbs=";
  };

  # The CLI bundle, as an ordinary derivation: every dependency is a fetcher
  # with its own hash, so nothing here pins a compile result.
  cliBundle = stdenv.mkDerivation {
    pname = "logseq-cli";
    inherit version src;

    nativeBuildInputs = [
      ocamlPkgs.dune_3
      ocamlPkgs.ocaml
      ocamlPkgs.findlib
      ocamlPkgs.melange
      nodejs
      pnpm
      zstd
      sqlite
    ];

    buildInputs = [
      melange-edn-melange
      melange-transit-melange
      melange-fetch
      humanize
      rrbvec
    ];

    # vite.config.mjs stamps the bundle with `new Date().toISOString()` unless
    # these are set; pinning them keeps successive builds identical.
    env = {
      LOGSEQ_BUILD_TIME = "1970-01-01T00:00:00.000Z";
      LOGSEQ_REVISION = version;
    };

    postPatch = ''
      sed -i '/packageManager/d' package.json
      # cli/test is the only consumer of melange-fest, which nixpkgs does not
      # carry and @bundle does not need; drop it so dune never resolves it.
      rm -rf cli/test
    '';

    buildPhase = ''
      runHook preBuild
      export HOME=$(mktemp -d)
      ${pnpmStoreHelper}
      install_pnpm_store ${pnpmDepsCli} cli --ignore-workspace
      cd cli && dune build @bundle
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 _build/default/dist/logseq-cli.js $out/logseq-cli.js
      runHook postInstall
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
