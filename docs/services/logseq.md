# Logseq

The self-hosted Logseq stack (web app, sync, publish) runs in the `logseq` micro VM against the Keycloak realm in `keycloak.nix`, using the modules of the `logseq` flake input.

## Android App

`packages.x86_64-linux.logseq-android` is the Android app pointed at this instance:
Keycloak sign-in and our sync/publish servers.
Unlike the web app, the Android app can't be configured at runtime, so these values are baked in at build time.
The package (`modules/packages/logseq-android.nix`) takes the web app's `clientConfig`, defined in `modules/system/hosts/server/hypervisor/services/logseq.nix`.

The build output is **unsigned**, and Android refuses to install an unsigned APK ("App not installed").
It is signed outside of Nix, so the signing key never ends up in the world-readable Nix store.

### Signing Key

Create it once:

```sh
nix shell nixpkgs#jdk -c keytool -genkeypair -keystore logseq.jks \
  -alias logseq -keyalg EC -groupname secp256r1 -validity 10000
```

`keytool` asks for a password and for certificate details (name, organisation, ...);
the details are only printed into the certificate, so anything works.
APK signing supports RSA, EC and DSA keys, but not Ed25519.

The keystore and its password are a secret.
Back them up!
Android only installs an update if it is signed with the same key as the installed app.
Losing the key means uninstalling the app (which deletes its local data) to install a newer build.

### Build and Sign

```sh
nix build path:.#logseq-android
nix shell nixpkgs#apksigner -c apksigner sign --ks logseq.jks \
  --out logseq.apk result/app-release-unsigned.apk
```

The APK is already zip-aligned (including 16 KB page alignment), so `zipalign` is not needed.
Copy `logseq.apk` to the phone and install it.

### Keycloak

The app is served from `http://localhost` inside the phone (Capacitor, `androidScheme: 'http'`),
so that origin has to be in the realm client's `webOrigins`, or the sign-in requests are blocked by CORS.

## Plugins

`modules/lib/logseqPlugins.nix` is the plugin list of both the desktop app and the web app.
To update a plugin, change its `version`, `asset` (the name of the release's zip) and `hash`.

Plugin settings can be declared there too (`settings`), but nothing is by default: they stay as set in each app.
Declared settings are public (the web app serves them), so no secrets.
Restart the desktop app after activating.
