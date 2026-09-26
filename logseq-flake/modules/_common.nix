# Shared FODs and helpers for every Logseq target (desktop, web app, sync
# server, ...). Every dependency is pinned by a hash on a fetcher:
# fetchFromGitHub for the sources, fetchPnpmDeps for npm, and fetchDeps — the
# local fetcher-shaped helper below — for the Maven repository that
# tools.deps would otherwise resolve over the network.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  clojure,
  writeShellScriptBin,
  git,
  cacert,
  pnpm_10,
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

  # Fetcher-shaped helper for Maven caches below. Like fetchPnpmDeps,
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

  # FOD that downloads Maven deps for the root deps.edn and — into the same
  # shared cache — for every subproject with its own deps.edn (deps/db-sync,
  # deps/publish). Uses setupGitLibs so git deps come from fetchFromGitHub
  # FODs, not network clones. Only $out/maven is kept.
  #
  # Those subprojects each resolve a little differently from root (db-sync
  # brings metosin/reitit and a newer org.clojure/core.async, pulling their
  # own transitive coordinates like fipp; deps/publish pins no
  # org.clojure/clojurescript of its own, so shadow-cljs drags in 1.12.145
  # next to root's 1.12.134). Resolving each one fully here beat guessing
  # individual missing coordinates one at a time, because Maven error
  # messages only ever name one missing artifact at a time. Prefer this — one
  # more `clj -P` pass over this one shared cache — for any future
  # subproject's deps.edn too, rather than forking a second multi-hundred-MB
  # Maven FOD.
  clojureDeps = fetchDeps {
    name = "logseq-${version}-clojure-deps";
    hash = "sha256-rmYvIlJJUAVOdQno5mBvDhL6gEMiIxSTVUJM6FIFEa8=";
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
      (cd deps/db-sync && clj -Sdeps "{:mvn/local-repo \"$out/maven\"}" -P -M:cljs)
      (cd deps/publish && clj -Sdeps "{:mvn/local-repo \"$out/maven\"}" -P -M:cljs)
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

  # UI package pnpm deps (packages/ui) — needed by gulp:build, so every
  # target that runs it (desktop, web app) needs this too.
  pnpmDepsUi = fetchPnpmDeps {
    pname = "logseq-ui";
    inherit src pnpm;
    fetcherVersion = 4;
    prePnpmInstall = "cd packages/ui";
    hash = "sha256-QDu6pz9/gGMo4eptxp9O0LCNQjxlWnNEvaJnvMb+HAE=";
  };

  # Upstream hardcodes its identity provider and sync/publish endpoints in the
  # sources. These are the upstream values; override any subset with
  # `<target>.override { clientConfig = { ... }; }` to point the client at a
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
    # Sign in against any OIDC provider rather than a Cognito user pool: the
    # provider's client id goes in cognitoClientId, and oauthDomain must serve
    # its token endpoint at /oauth2/token (see ../examples/keycloak.nix).
    # userPoolId and cognitoIdp are then unused.
    oidc = false;
  };

  # Patch the ClojureScript sources; must run before the cljs compile. Shared
  # by every target that ships the cljs client bundle (desktop, web app,
  # android) — the sync server needs no equivalent, its identity-provider
  # config is plain runtime env vars (see sync.nix).
  applyClientConfig =
    cfg:
    ''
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
    ''
    # Everything Cognito-specific in the login UI is the one `aws-amplify/auth`
    # namespace packages/ui/src/amplify imports, so swapping that module is the
    # whole change; the cljs side already takes plain tokens.
    + lib.optionalString cfg.oidc ''
      cp ${./_oidc-auth.ts} packages/ui/src/amplify/oidc.ts
      substituteInPlace packages/ui/src/amplify/ui.tsx \
        --replace-fail "from 'aws-amplify/auth'" "from './oidc'"
      substituteInPlace packages/ui/src/amplify/index.ts \
        --replace-fail "from 'aws-amplify/auth'" "from './oidc'" \
        --replace-fail "import { init } from './core'" "import { init } from './oidc'"
    '';

  # Every target opens its build the same way, so the recipe lives here rather
  # than five times over. `packageJsons` is every package.json the build reads:
  # the corepack `packageManager` pin has to come out of all of them, including
  # the repo root's even when only a subproject is being built, because
  # pnpm-workspace.yaml marks the root as the workspace and pnpm resolves the
  # pin from there too — leave one in and pnpm tries to download pnpm itself
  # over the network, which the sandbox denies. Clients add
  # `applyClientConfig` after this; nothing depends on the order.
  setupSources =
    { packageJsons }:
    ''
      export HOME=$(mktemp -d)
      sed -i '/packageManager/d' ${lib.concatStringsSep " " packageJsons}
      ${setupGitLibs}
      ${pnpmStoreHelper}
    '';

  # Every standalone pnpm subproject (desktop's CLI, its static electron app,
  # the sync server, ...) is its own package.json/pnpm-lock.yaml outside the
  # root workspace, fetched the same way — factored once since desktop.nix
  # and sync.nix both hit this shape independently.
  mkPnpmDeps =
    {
      pname,
      subdir,
      hash,
    }:
    fetchPnpmDeps {
      inherit
        pname
        src
        pnpm
        hash
        ;
      fetcherVersion = 4;
      prePnpmInstall = "cd ${subdir}";
      pnpmInstallFlags = [ "--ignore-workspace" ];
    };

  # Every such subproject also needs its own offline pnpm install, so define
  # the dance once: fetchPnpmDeps v4 hands over a tarred store whose index
  # ships as SQL rather than a ready sqlite database. Build phases share one
  # shell, so the function is visible from preBuild and postBuild alike.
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
in
{
  inherit
    version
    rev
    pnpm
    src
    setupGitLibs
    fakeGit
    fetchDeps
    clojureDeps
    clojureWithDeps
    pnpmDepsRoot
    pnpmDepsUi
    mkPnpmDeps
    defaultClientConfig
    applyClientConfig
    pnpmStoreHelper
    setupSources
    ;
}
