# Keycloak

Keycloak runs in the `keycloak` micro VM and provides sign-in for the Logseq stack (see [Logseq](logseq.md), realm `logseq`), and for Grafana and Freenet (realm `krsnik`).
Freenet has no login of its own, so oauth2-proxy asks for one in front of it (`freenet.nix`).
It keeps no state: the VM's volumes are wiped on every start, and the realms, their clients and their users are imported from `keycloak.nix` each time.

## MFA (TOTP)

The user has an `otp` credential next to the password, fed from the sops secret `realms/logseq/users/kristian/totp`.
Keycloak's default browser login asks for a code whenever a user has one, so every sign-in (the Logseq apps' device flow, MCP clients) asks for it without any change on the client side.

### Secret

Keycloak stores the secret as a plain string and hands authenticator apps the Base32 encoding of its bytes.
So there are two forms of the same secret: the plain one goes into sops, the Base32 one into the authenticator app.

Generate a random plain secret and its Base32 form:

```sh
secret=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)
printf '%s' "$secret" | base32 | tr -d '='
echo "$secret"
```

Put the plain secret into the sops file (`sops secrets/services/keycloak.sops.yaml`):

```yaml
realms:
  logseq:
    users:
      kristian:
        totp: <plain secret>
```

### Authenticator App

Add the Base32 form to the authenticator app, either typed in (TOTP, SHA1, 6 digits, 30 seconds)
or as a QR code:

```sh
nix shell nixpkgs#qrencode -c qrencode -t ansiutf8 \
  "otpauth://totp/Keycloak:kristian?secret=<Base32 secret>&issuer=Keycloak&algorithm=SHA1&digits=6&period=30"
```

Check that the app and the secret agree before deploying: the app's current code has to match

```sh
nix shell nixpkgs#oath-toolkit -c oathtool --totp -b <Base32 secret>
```

Afterwards, clear the secret from the shell (`unset secret`) and the terminal scrollback.

Changing the secret means updating both sops and the app, then redeploying.
