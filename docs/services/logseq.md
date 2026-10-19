# Logseq

## 1 Scope

This document describes the self-hosted Logseq stack and how its Android app is built and signed.

## 2 Normative references

The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document.

- [Keycloak](keycloak.md)

## 3 Terms and definitions

### 3.1

**APK**

Android package

file format in which Android apps are distributed and installed

## 4 General

The self-hosted Logseq stack (web app, sync, publish) runs in the `logseq` micro VM against the Keycloak realm in `keycloak.nix`, using the modules of the `logseq` flake input.

## 5 Android app

### 5.1 General

`packages.x86_64-linux.logseq-android` is the Android app configured for this instance: Keycloak sign-in and the own sync and publish servers.
Unlike the web app, the Android app cannot be configured at runtime, so these values are set at build time.
The package (`modules/packages/logseq-android.nix`) takes the `clientConfig` of the web app, defined in `modules/system/hosts/server/hypervisor/services/logseq.nix`.

The build output is unsigned, and Android refuses to install an unsigned APK ("App not installed").
The APK is signed outside of Nix, so that the signing key never enters the world-readable Nix store.

### 5.2 Signing key

Create the key once:

```sh
nix shell nixpkgs#jdk -c keytool -genkeypair -keystore logseq.jks \
  -alias logseq -keyalg EC -groupname secp256r1 -validity 10000
```

`keytool` asks for a password and for certificate details (name, organization, ...).
The details are only written into the certificate, so any values are accepted.

NOTE 1 APK signing supports RSA, EC and DSA keys, but not Ed25519.

The keystore and its password are secrets and shall be backed up.
Android installs an update only if it is signed with the same key as the installed app.

NOTE 2 Without the key, a newer build can only be installed after uninstalling the app, which deletes its local data.

### 5.3 Building and signing

```sh
nix build path:.#logseq-android
nix shell nixpkgs#apksigner -c apksigner sign --ks logseq.jks \
  --out logseq.apk result/app-release-unsigned.apk
```

The APK is already zip-aligned, including 16 KB page alignment, so `zipalign` is not needed.
Copy `logseq.apk` to the phone and install it.

### 5.4 Keycloak client

The app is served from `http://localhost` inside the phone (Capacitor, `androidScheme: 'http'`).
This origin shall be listed in the `webOrigins` of the realm client, otherwise CORS blocks the sign-in requests.
