# Keycloak

## 1 Scope

This document describes the Keycloak instance that provides sign-in for the Logseq stack, and how its TOTP secret is managed.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

### 3.1

**TOTP**

time-based one-time password

### 3.2

**plain secret**

TOTP secret in the form that Keycloak stores and that is kept in sops

### 3.3

**Base32 secret**

Base32 encoding of the bytes of the plain secret (3.2), in the form that authenticator apps use

## 4 General

Keycloak runs in the `keycloak` micro VM and provides sign-in for the Logseq stack (see [Logseq](logseq.md)).
It keeps no state: the volumes of the VM are wiped on every start, and the realm, its client and its users are imported from `keycloak.nix` each time.

## 5 Multi-factor authentication

The user has an `otp` credential in addition to the password, taken from the sops secret `realms/logseq/users/kristian/totp`.
The default browser login of Keycloak asks for a code whenever a user has an `otp` credential, so every sign-in (the device flow of the Logseq apps, MCP clients) asks for it without changes on the client.

## 6 Secret management

### 6.1 Generating a secret

Generate a random plain secret and its Base32 secret:

```sh
secret=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)
printf '%s' "$secret" | base32 | tr -d '='
echo "$secret"
```

Put the plain secret into the sops file (`sops secrets/keycloak.sops.yaml`):

```yaml
realms:
  logseq:
    users:
      kristian:
        totp: <plain secret>
```

### 6.2 Authenticator app

Add the Base32 secret to the authenticator app, either entered manually (TOTP, SHA1, 6 digits, 30 seconds) or as a QR code:

```sh
nix shell nixpkgs#qrencode -c qrencode -t ansiutf8 \
  "otpauth://totp/Keycloak:kristian?secret=<Base32 secret>&issuer=Keycloak&algorithm=SHA1&digits=6&period=30"
```

Before deployment, the current code of the app shall match the output of:

```sh
nix shell nixpkgs#oath-toolkit -c oathtool --totp -b <Base32 secret>
```

Afterwards, the secret shall be cleared from the shell (`unset secret`) and from the terminal scrollback.

### 6.3 Changing the secret

A changed secret shall be updated in both sops and the authenticator app, followed by a redeployment.
