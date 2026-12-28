# AT Protocol

The `pds` microvm (`pds.krsnik.at`) is the Personal Data Server: it holds the accounts, each with its identity, posts and follows, for every app that speaks the protocol.
The apps themselves are hosted by others and sign in to it.
What an account publishes is public.

The name ends up in each account's public identity, so choose it before creating one: changing it later means migrating.

## Set up

1. `just generate-secrets pds`. Put the printed keys into the inventory (`sshHostKey`, `age`), then `just secrets-sync`.
1. Hash the generated `mailer/password` for the mail account: `sops decrypt --extract '["mailer"]["password"]' secrets/services/pds.sops.yaml | nix run nixpkgs#mkpasswd -- -s -m bcrypt`.
   Set it with `sops secrets/services/mail.sops.yaml` as `mailserver/pds@krsnik.at/hashedPassword`.
1. On TrueNAS: a zvol and NVMe-oF target `pds` for the host NQN in `pds.nix`, with the two DH-CHAP keys; an ext4 filesystem with the UUID in `pds.nix` (`mkfs.ext4 -U <uuid>`); a snapshot task.
1. On the router: the static lease from the inventory.
1. Deploy homebase first (the new vhost), then hypervisor.

Keep a copy of `plc-rotation-key` outside this machine: with it the account's identity can be recovered even if the PDS is lost.

## Create an account

One account per identity, each with its own email address (any address of the mail domains arrives, they are catch-alls). On the `pds` microvm:

```sh
sudo pdsadmin account create kristian@krsnik.at kristian.pds.krsnik.at
```

It prints the password and the DID (`did:plc:…`).
Apps sign in with the server `https://pds.krsnik.at`.
New accounts need an invite code, which only the admin can create, so nobody else can open one here.

An existing account can be moved here instead, with `goat account migrate`.
It keeps its DID, posts and followers.

## Handle

`kristian.pds.krsnik.at` itself doesn't resolve, as there is no wildcard vhost. The handle becomes the identity's own domain instead, which also proves that the account is genuine:

1. Publish the DID, in `pds.nix` next to `nixos`, and deploy homebase, which syncs the DNS:

   ```nix
   host.dns.zones."krezzlu.com"._atproto.TXT.values = [ "did=did:plc:…" ];
   ```

1. Change the handle in an app, e.g. Bluesky: Settings → Account → Handle → I have my own domain → `krezzlu.com`.
1. Set the display name in the profile: it is free text, and what apps show first.

The account shows one handle at a time. Both `krezzlu.com` and `krsnik.at` have the record, so it can switch between them; keep the one of the handle in use, or apps show it as invalid.

A second identity is another account with its own DID and the same record for its own name.
Every account's server is public, so accounts on this PDS can be linked to each other and to `krsnik.at`.
