# Logseq built from source: the Android app — IMPURE STEPPING STONE.
#
# Unlike every other target in this directory, this whole build (Gradle
# resolving AndroidX/Kotlin/Compose/AGP from Google/JCenter/MavenCentral)
# is wrapped as a single fixed-output derivation, via _common.nix's
# fetchDeps helper. That's a deliberate, documented compromise, not the
# pattern to copy:
#
#   - Gradle has no lockfile upstream to pin against (unlike deps.edn's
#     :mvn/version pins or pnpm-lock.yaml), so there is no equivalent yet
#     of the clojureDeps/pnpmDeps fetch-then-build split every other
#     target uses. This FOD hash-pins a *compile result*, so — unlike
#     desktop.nix/webapp.nix, where `clientConfig` alone is enough —
#     overriding `clientConfig` here ALSO requires overriding `hash`
#     (build once with `hash = lib.fakeHash` to discover the real value;
#     see nix-fod-config-independence in project memory for why an FOD
#     can't just absorb a config override the way an ordinary derivation
#     can). It will also need a hash bump whenever the build genuinely
#     isn't reproducible for unrelated reasons (Gradle/AGP output commonly
#     embeds timestamps or non-deterministic ordering; unlike the cljs
#     Closure-renaming case, this has not been verified stable across
#     rebuilds).
#   - ponytail: single mega-FOD instead of a real Gradle-dependency-cache
#     FOD + offline build. Upgrade path: capture just `~/.gradle/caches`
#     from a real network build (same philosophy as clojureDeps/pnpmDeps),
#     then run `./gradlew --offline assembleRelease` against it in an
#     ordinary (non-FOD) derivation, which would make `clientConfig`
#     overrides free (no hash dance) and give per-input rebuilds. Not
#     attempted yet — the dependency set is large enough that the capture
#     step needs its own iteration budget.
let
  # A plain callPackage function, so `.override { clientConfig = ...; }`
  # keeps working and the derivation stays usable from an overlay.
  package =
    {
      lib,
      stdenv,
      pkgs,
      callPackage,
      jdk21,
      cacert,
      nodejs,
      pnpmConfigHook,
      autoPatchelfHook,
      zlib,
      ncurses5,

      # Identity provider and sync/publish endpoints; see _common.nix's
      # defaultClientConfig for the keys. Any subset may be overridden — but
      # because this whole build is one fixed-output derivation (see the file
      # header), changing clientConfig changes the build output, so `hash`
      # MUST be overridden alongside it (build once with `hash = lib.fakeHash`
      # to discover the real value, same dance as any other FOD's hash). The
      # default `hash` below only matches the default `clientConfig`.
      clientConfig ? { },
      hash ? "sha256-bC56za0U8tuqbdfQ+OOSwzVVF6tq5dGE+F7q7xcIpgM=",
    }:

    let
      common = callPackage ./_common.nix { };
      cfg = common.defaultClientConfig // clientConfig;

      # androidenv's SDK components are marked unfree and gate on an explicit
      # license acceptance; the ambient pkgs used elsewhere in this flake
      # doesn't set either, so re-import nixpkgs locally just for this rather
      # than threading allowUnfree through the whole flake's config.
      androidenv =
        (import pkgs.path {
          system = pkgs.stdenv.hostPlatform.system;
          config.allowUnfree = true;
          config.android_sdk.accept_license = true;
        }).androidenv;
      inherit (common)
        version
        src
        pnpm
        setupGitLibs
        fakeGit
        fetchDeps
        clojureWithDeps
        pnpmDepsRoot
        pnpmDepsUi
        pnpmStoreHelper
        applyClientConfig
        ;

      androidComposition = androidenv.composeAndroidPackages {
        platformVersions = [ "36" ];
        buildToolsVersions = [
          "34.0.0" # apksigner — matches upstream CI, independent of compileSdk
          "35.0.0" # some AAR subprojects (e.g. capacitor-secure-storage) pin this
          "36.0.0"
        ];
        includeNDK = false;
        includeEmulator = false;
        includeSystemImages = false;
      };

      # Gradle execs aapt2 (a prebuilt ELF binary bundled in build-tools) as a
      # long-lived "daemon" subprocess by its raw path, not through PATH or a
      # nix wrapper — so its unpatched interpreter/rpath makes it fail to start
      # at all ("Daemon startup failed") under the Nix sandbox. Copy the SDK to
      # a writable derivation and autoPatchelf every native binary in it once,
      # rather than patching aapt2 alone (dx/zipalign/etc. hit the same issue).
      androidSdkPatched = stdenv.mkDerivation {
        pname = "androidsdk-patched";
        version = androidComposition.androidsdk.version or "0";
        dontUnpack = true;
        nativeBuildInputs = [ autoPatchelfHook ];
        buildInputs = [
          stdenv.cc.cc.lib
          zlib
          ncurses5
        ];
        # renderscript's *.so under build-tools/*/renderscript/lib/packaged/ are
        # Android-target (bionic libc) libraries bundled *into the app*, not host
        # executables — they want liblog.so/libjnigraphics.so, which only exist
        # on-device. Nothing here runs them on the host, so a missing RPATH for
        # them is harmless; only the actual host tools (aapt2, aidl, ...) matter.
        autoPatchelfIgnoreMissingDeps = [
          "liblog.so"
          "libjnigraphics.so"
        ];
        installPhase = ''
          runHook preInstall
          cp -rL ${androidComposition.androidsdk} $out
          chmod -R u+w $out
          runHook postInstall
        '';
      };
    in
    fetchDeps {
      name = "logseq-${version}-android-apk";
      inherit hash src;

      nativeBuildInputs = [
        nodejs
        pnpm
        pnpmConfigHook
        clojureWithDeps
        fakeGit
        androidSdkPatched
        jdk21
        cacert
      ];

      pnpmDeps = pnpmDepsRoot;

      # Network access (Gradle/Maven/Google downloads) is only possible here
      # because this whole derivation is fixed-output; see the file header.
      impureEnvVars = lib.fetchers.proxyImpureEnvVars;

      env = {
        CI = "1";
        LOGSEQ_REVISION = version;
        LOGSEQ_SENTRY_DSN = "";
        LOGSEQ_POSTHOG_TOKEN = "";
        JAVA_HOME = jdk21;
        ANDROID_HOME = "${androidSdkPatched}/libexec/android-sdk";
        ANDROID_SDK_ROOT = "${androidSdkPatched}/libexec/android-sdk";
        GRADLE_OPTS = "-Dorg.gradle.daemon=false";
      };

      preConfigure = ''
        export HOME=$(mktemp -d)
        sed -i '/packageManager/d' package.json packages/ui/package.json
        ${applyClientConfig cfg}
        ${setupGitLibs}
        ${pnpmStoreHelper}
      '';

      preBuild = ''
        install_pnpm_store ${pnpmDepsUi} packages/ui
      '';

      buildPhase = ''
        runHook preBuild

        pnpm gulp:buildMobile
        pnpm cljs:release-mobile
        pnpm webpack-mobile-build

        # capacitor.config.ts reads static/package.json for the app version
        # string; nothing in the mobile pipeline creates it otherwise (only
        # desktop.nix's postBuild does, for the electron app).
        cp resources/package.json static/package.json

        pnpm exec cap sync android

        # AGP resolves its own aapt2 build from Google's Maven repo at build
        # time (a different binary than the one in build-tools/, so patching
        # the SDK alone doesn't reach it) and execs it directly as a daemon —
        # override it with the already-autoPatchelf'd copy from androidSdkPatched.
        (cd android && ./gradlew \
          -Pandroid.aapt2FromMavenOverride=${androidSdkPatched}/libexec/android-sdk/build-tools/36.0.0/aapt2 \
          assembleRelease)

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall
        mkdir -p $out
        find android/app/build/outputs/apk -name '*.apk' -exec install -Dm644 {} -t $out \;
        runHook postInstall
      '';

      meta = {
        description = "Logseq for Android (unsigned APK, impure stepping-stone build — see file header)";
        homepage = "https://github.com/logseq/logseq";
        license = lib.licenses.agpl3Only;
        platforms = [ "x86_64-linux" ];
      };
    };
in
{
  perSystem =
    {
      pkgs,
      system,
      lib,
      ...
    }:
    {
      # The Android SDK binaries this needs are x86_64-only. The condition
      # has to sit inside `packages`, not around the whole perSystem module:
      # a module whose very shape depends on `system` defeats flake-parts'
      # static analysis of which outputs exist, and `nix flake check` fails
      # on the `formatter` output it can then no longer rule out.
      packages = lib.optionalAttrs (system == "x86_64-linux") {
        logseq-android = pkgs.callPackage package { };
      };
    };
}
