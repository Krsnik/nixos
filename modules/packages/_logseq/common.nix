# Shared FODs and helpers for all Logseq package targets.
# Each per-target package imports this and gets the shared src, git deps,
# clojure deps, and pnpm deps. Target-specific FODs stay in their own files.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  writeShellScriptBin,
  clojure,
  git,
  cacert,
  pnpm_10,
  ...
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

  # FOD that downloads Maven deps for the root deps.edn. Uses setupGitLibs
  # (same as sync/publish) so git deps come from fetchFromGitHub FODs, not
  # network clones. Only $out/maven is kept.
  clojureDeps = stdenv.mkDerivation {
    name = "logseq-${version}-clojure-deps";
    inherit src;

    nativeBuildInputs = [
      clojure
      git
      cacert
    ];
    impureEnvVars = lib.fetchers.proxyImpureEnvVars;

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
      find $out -type f -exec touch -t 197001010000 {} + 2>/dev/null || true
      find $out -type d -exec touch -t 197001010000 {} + 2>/dev/null || true
    '';

    dontFixup = true;
    outputHash = "sha256-1tAvCoeUB3cPD73fxUXmY8sND2fcItbl/HzhuFppG6I=";
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
  };

  # Wrapper that routes clojure to the pre-fetched Maven repo.
  clojureWithDeps = writeShellScriptBin "clojure" ''
    exec ${lib.getExe clojure} -Sdeps '{:mvn/local-repo "${clojureDeps}/maven"}' "$@"
  '';

  # Build {clojureDeps, clojureWithDeps, pnpmDeps} for a monorepo subproject
  # (deps/X). Used by sync.nix and publish.nix — same pattern, different
  # subdir and hashes.
  mkSubprojectDeps =
    {
      name,
      subdir,
      hash,
      pnpmHash,
    }:
    let
      subClojureDeps = stdenv.mkDerivation {
        name = "logseq-${version}-${name}-clojure-deps";
        inherit src;
        nativeBuildInputs = [
          clojure
          git
          cacert
        ];
        impureEnvVars = lib.fetchers.proxyImpureEnvVars;
        buildPhase = ''
          export HOME=$(mktemp -d)
          ${setupGitLibs}
          mkdir -p $out/maven
          cd ${subdir}
          clj -Sdeps "{:mvn/local-repo \"$out/maven\"}" -P -M:cljs
          find $out/maven -type f \( \
            -name \*.lastUpdated \
            -o -name resolver-status.properties \
            -o -name _remote.repositories \) -delete
          find $out -type f -exec touch -t 197001010000 {} + 2>/dev/null || true
          find $out -type d -exec touch -t 197001010000 {} + 2>/dev/null || true
        '';
        dontFixup = true;
        outputHash = hash;
        outputHashMode = "recursive";
        outputHashAlgo = "sha256";
      };
    in
    {
      clojureDeps = subClojureDeps;
      clojureWithDeps = writeShellScriptBin "clojure" ''
        exec ${lib.getExe clojure} -Sdeps '{:mvn/local-repo "${subClojureDeps}/maven"}' "$@"
      '';
      pnpmDeps = fetchPnpmDeps {
        pname = "logseq-${name}";
        inherit src pnpm;
        fetcherVersion = 4;
        prePnpmInstall = "cd ${subdir}";
        pnpmInstallFlags = [ "--ignore-workspace" ];
        hash = pnpmHash;
      };
    };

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

  # Substitute hardcoded Cognito/OAuth2 and default sync/publish addresses
  # in the client source. Values default to upstream; override via the
  # attributes to build a self-hosted client.
  applyClientConfig =
    {
      cognitoClientId ? "69cs1lgme7p8kbgld8n5kseii6",
      oauthDomain ? "logseq-prod.auth.us-east-1.amazoncognito.com",
      apiDomain ? "api.logseq.com",
      cognitoIdp ? "https://cognito-idp.us-east-1.amazonaws.com/",
      userPoolId ? "us-east-1_dtagLnju8",
      publishApiBase ? "https://logseq.io",
      syncWsUrl ? "wss://api.logseq.io/sync/%s",
      syncHttpBase ? "https://api.logseq.io",
    }:
    ''
      substituteInPlace deps/common/src/logseq/common/cognito_config.cljs \
        --replace-fail '"69cs1lgme7p8kbgld8n5kseii6"' '"${cognitoClientId}"' \
        --replace-fail '"logseq-prod.auth.us-east-1.amazoncognito.com"' '"${oauthDomain}"'
      substituteInPlace src/main/frontend/config.cljs \
        --replace-fail '"api.logseq.com"' '"${apiDomain}"' \
        --replace-fail '"https://cognito-idp.us-east-1.amazonaws.com/"' '"${cognitoIdp}"' \
        --replace-fail '"us-east-1_dtagLnju8"' '"${userPoolId}"' \
        --replace-fail '"https://logseq.io"' '"${publishApiBase}"' \
        --replace-fail '"wss://api.logseq.io/sync/%s"' '"${syncWsUrl}"' \
        --replace-fail '"https://api.logseq.io"' '"${syncHttpBase}"'
    '';

in
{
  inherit version src pnpm;
  inherit
    setupGitLibs
    fakeGit
    clojureDeps
    clojureWithDeps
    ;
  inherit pnpmDepsRoot pnpmDepsUi;
  inherit applyClientConfig mkSubprojectDeps;
}
