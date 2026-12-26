# Mailserver

The mailserver is [simple-nixos-mailserver](https://nixos-mailserver.readthedocs.io/) (Postfix, Dovecot, rspamd) with Radicale and Roundcube.

- `modules/system/configuration/server/mailserver.nix`: the service, the same on every mailserver: accounts, aliases, MTA-STS.
- `modules/system/modules/mailserver-dane/`: DANE, the module and its shell helpers (`dane.sh`).
- The host module (e.g. `modules/system/hosts/server/vps/vps.nix`): everything that only applies to that machine, like its TLS key number or turning off IPv6 because of its provider.

The examples use `example.com` as the mail domain, `mail.example.com` as the mailserver (MX), `1.2.3.4` as its IPv4 and `<host>` as its name in `nixosConfigurations`.
All DNS records are "DNS only" when the zone is on Cloudflare; mail can't be proxied.

## Host requirements

- Port 25 open in both directions (many providers block it until asked).
- An IPv4 that is on no blocklist, see [Spamhaus](https://check.spamhaus.org).
- rDNS (PTR) of the IP set to the mailserver's name (`mail.example.com`), at the hosting provider.
- IPv6 only with a /64 (or more) routed to this server alone, see [IPv6](#ipv6).

## DNS records

The mailserver module declares these records for every domain in `mailserver.domains` (see [DNS](dns.md)); the tables show what ends up in each zone.
For zones that `dns-sync` doesn't manage yet, they still have to be set by hand.

For the domain the mailserver is named after (`example.com`):

| Name | Type | Content | Purpose |
| ----------------- | ---- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| `mail` | A | `1.2.3.4` | the mailserver |
| `@` | MX | `10 mail.example.com.` | where mail for the domain goes |
| `@` | TXT | `v=spf1 mx -all` | only the MX may send for the domain |
| `mail._domainkey` | TXT | `v=DKIM1; k=rsa; p=<public key>` | DKIM, see [DKIM](#dkim) |
| `_dmarc` | TXT | `v=DMARC1; p=reject; ... rua=mailto:dmarc@example.com` | DMARC, see [Reports](#reports) |
| `@` | CAA | `0 issue "letsencrypt.org"` | only Let's Encrypt may issue certificates (from the ACME config, see [DNS](dns.md#records)) |
| `_smtp._tls` | TXT | `v=TLSRPTv1; rua=mailto:tlsrpt@example.com` | TLS reports, see [TLS-RPT](#tls-rpt) |
| `mta-sts` | A | `1.2.3.4` | serves the MTA-STS policy |
| `_mta-sts` | TXT | `v=STSv1; id=<policy hash>` | turns MTA-STS on, see [MTA-STS](#mta-sts) |
| `_25._tcp.mail` | TLSA | `3 1 1 <hash>`, one per key from `tlsKey` on | DANE, see [DANE](#dane) |

Autodiscovery (RFC 6186), so mail clients find the server.
The records are derived from `mailserver.listeners`: only enabled listeners get one, with their port.
Submission on 587 and IMAP on 143 (STARTTLS) are off, as the mailserver's default since 25.11: RFC 8314 deprecates them, and a STARTTLS connection starts in plaintext, where an attacker in the path can strip the upgrade.
Clients use implicit TLS on 465 and 993:

| Name | Type | Content |
| ------------------- | ---- | --------------------------- |
| `_submissions._tcp` | SRV | `5 0 465 mail.example.com.` |
| `_imaps._tcp` | SRV | `5 0 993 mail.example.com.` |

DNSSEC must be on for the zone; DANE doesn't work without it.

### Additional domains

Every other domain in `mailserver.domains` uses the **same** mailserver name: MX, SRV records and the MTA-STS policy point to `mail.example.com`, not to `mail.<other domain>`.
The certificate only covers the mailserver's own name, and MTA-STS and DANE check exactly that name.

Per additional domain: MX, SPF, DKIM (its own key), DMARC, CAA, `_smtp._tls`, `mta-sts` A and `_mta-sts` TXT, pointing to that domain's own report addresses.
No TLSA records: they belong to the MX name, not to the domain.

### Cloudflare

With a CAA record in place, Cloudflare adds the CAs of its "Universal SSL" to the answer (Sectigo, DigiCert, Google, SSL.com), which weakens the record.
If no hostname in the zone is proxied, turn it off under SSL/TLS → Edge Certificates → Disable Universal SSL.

Cloudflare caches "no such record" for 30 minutes: a record queried before it existed can take that long to show up at public resolvers.
Check against the zone's own nameserver instead: `dig +short TXT _mta-sts.example.com @<ns>.ns.cloudflare.com`.

## DKIM

The key is generated on the server in `/var/dkim`. The DNS record is in `/var/dkim/example.com.mail.txt`:

```txt
mail._domainkey IN TXT "v=DKIM1; k=rsa; s=email; p=<public-key>" ; ----- DKIM mail for example.com
```

## Accounts

Passwords are bcrypt hashes in the host's sops file (`mailserver/<address>/hashedPassword`):

```sh
nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
```

Renaming an account moves its mailbox:

1. Rename the secret in sops (the hash stays, so does the password):

   ```sh
   h=$(sops decrypt --extract '["mailserver"]["old@example.com"]["hashedPassword"]' secrets/hosts/<host>.sops.yaml)
   sops set secrets/hosts/<host>.sops.yaml '["mailserver"]["new@example.com"]["hashedPassword"]' "$(jq -n --arg v "$h" '$v')"
   sops unset secrets/hosts/<host>.sops.yaml '["mailserver"]["old@example.com"]'
   ```

1. Rename the account in `mailserver.nix`, keep the old address as an alias if it is published anywhere, deploy.

1. Move the mailbox before mail creates the new one:

   ```sh
   just remote <host> 'sudo systemctl stop postfix dovecot \
     && test ! -e /var/vmail/example.com/new \
     && sudo mv /var/vmail/example.com/old /var/vmail/example.com/new; \
     sudo systemctl start dovecot postfix'
   ```

1. Update every client that logs in: Dovecot only accepts the account name, not its aliases.

## Reports

`reports@example.com` collects machine-generated reports, read by [dmarc-report-viewer](https://github.com/cry-inc/dmarc-report-viewer) (a microvm on the hypervisor, `mail-reports.nix`, behind `mail-reports.example.com`), which handles DMARC and SMTP TLS reports from one mailbox.
The addresses in DNS are aliases of it, one per protocol and domain: `dmarc@<domain>` for DMARC, `tlsrpt@<domain>` for TLS-RPT.

## IPv6

The mailserver has no AAAA record when its provider hands out addresses from a /64 shared with other customers (Gandi Cloud does).
Spamhaus lists IPv6 per /64, so one spamming neighbour gets the whole /64, and this server, listed.

Without an AAAA record, Postfix must not send over IPv6 either: the address would come from the shared /64 and fail SPF (`mx` only covers the A record).
In the host module:

```nix
services.postfix.settings.main.inet_protocols = "ipv4";
```

internet.nl's IPv6 check stays red; that's accepted. With a provider that routes a /64 to the server alone: AAAA for `mail` and `mta-sts`, rDNS for the IPv6, and drop the setting.

## MTA-STS

Tells sending servers to deliver only over TLS with a valid certificate for the listed MX, instead of falling back to plaintext.
Protects from the second delivery on (the sender caches the policy); DANE protects from the first.

`mailserver.nix` serves the policy at `https://mta-sts.<domain>/.well-known/mta-sts.txt` for every domain in `mailserver.domains`:

```txt
version: STSv1
mode: enforce
mx: mail.example.com
max_age: 86400
```

| Line | Meaning |
| --------- | ------------------------------------------------------------------------------------------------------------------- |
| `mode` | `enforce`: no TLS, no delivery (the sender retries, then bounces). `testing`: deliver and only report. `none`: off. |
| `mx` | MX names senders may deliver to; must match the MX records and the certificate. |
| `max_age` | how long senders cache the policy, in seconds. Raise to `604800` (a week) once it has run cleanly. |

The `_mta-sts` TXT record turns it on. Its `id` (up to 32 letters and digits) tells senders whether the policy changed; without a new `id` they keep the cached one until `max_age` runs out.
`mailserver.nix` derives it from the policy (the first 20 hex digits of its SHA-256), so it changes exactly when the policy does.

Setting up, in this order (the certificate needs the A record, a failed certificate makes deploy-rs roll back):

1. `mta-sts` A record for every domain.
1. Deploy.
1. Check: `curl https://mta-sts.example.com/.well-known/mta-sts.txt`.
1. `_mta-sts TXT "v=STSv1; id=<policy hash>"` for every domain (generated, see [DNS](dns.md)).

Changing the policy: change it in `mailserver.nix` and deploy; the `id` follows (by hand in zones `dns-sync` doesn't manage).
Rolling back: `mode: none`, deploy. Senders that don't check the `id` drop the old policy within `max_age`.

## TLS-RPT

`_smtp._tls TXT "v=TLSRPTv1; rua=mailto:tlsrpt@<domain>"`: large senders (Google, Microsoft, ...) send a daily report about TLS connections to the domain, successful and failed, with reasons.
Works without MTA-STS and DANE, and is the early warning for both: a failing certificate or TLSA record shows up here before people notice bounces.
Reports arrive in the [reports mailbox](#reports).

## DANE

### What it does

`_25._tcp.mail.example.com TLSA 3 1 1 <hash>`, signed with DNSSEC, tells sending servers that `mail.example.com` must be reached over TLS and that its key has this hash.
DANE senders (Microsoft, Posteo, mailbox.org, GMX/Web.de, ...) then refuse plaintext and every other key, from the first connection on.

| Field | Value | Meaning |
| ------------- | ------------------------- | ---------------------------------------------------------------------------------- |
| usage | `3`, DANE-EE | pins the server's own key; CA, expiry and name are not checked (RFC 7672). |
| selector | `1`, SubjectPublicKeyInfo | hashes only the public key, so renewed certificates with the same key still match. |
| matching type | `1`, SHA-256 | the record holds the SHA-256 of the key. |

Two records are published, the key in use and the next one, so a key change never leaves a gap (internet.nl checks this as "rollover scheme").

What breaks delivery is a **wrong** record: a valid, signed TLSA that doesn't match the served key makes DANE senders hold mail back and eventually bounce it.
A **missing** record is safe (senders fall back to normal STARTTLS); broken DNSSEC breaks all validating senders, with or without DANE.

### How the key stays fixed

lego, the ACME client, generates a new key whenever a certificate's ACME options change (key type, flags, server, DNS provider).
So the key doesn't come from lego: `nixosModules.mailserver-dane` passes lego a key from sops and a CSR (`security.acme.certs.<fqdn>.csr`/`csrKey`), and lego only gets that key signed, on every renewal.

Each mailserver has numbered keys:

- private key: `mailserver/tls-key-<N>` in `secrets/hosts/<host>.sops.yaml`,
- CSR (public): `<csrDir>/key-<N>.csr`, next to the host module (e.g. `modules/system/hosts/server/vps/tls/`),
- in the host module: `mailserver-dane = { tlsKey = <N>; csrDir = "<path from the project root>"; };`.

`just new-mail-tls-key <host> <N>` generates a key, stores it in sops and writes the CSR and the record data (`key-<N>.tlsa`). It refuses to replace an existing key.
`checks.<system>.mailserver-dane` verifies that every `key-<N>.tlsa` belongs to the CSR next to it.

The key only changes when `tlsKey` changes, which is a rollover.

### The TLSA records

The mailserver module declares `_25._tcp.<mail name> TLSA` for every key from `tlsKey` on that has a `key-<N>.tlsa`: the key in use and the prepared next one.
Older keys drop out once `tlsKey` has moved past them. `dns-sync` publishes them from **homebase's deployed** configuration, so a change reaches DNS when homebase is deployed, not vps.

The order is what keeps mail flowing: a record must never point only at keys the server doesn't serve.
So vps (the served key) is deployed **before** homebase (the published records) whenever `tlsKey` moves.

Guards, because a wrong record locks DANE senders out:

- **Key files** (both hosts refuse to evaluate otherwise): every `key-<N>.csr` has its `.tlsa` and vice versa, `key-<tlsKey>` exists, at least one next key exists, and nothing below `tlsKey` is left. Numbers only go up: `just new-mail-tls-key` refuses numbers below `tlsKey`, so a retired key can't come back.
- **Deploy order** (`DaneGuard` in `modules/system/modules/dns/octodns/dns_sync.py`): before publishing, the sync reads the key the mailserver serves (on port 465, same certificate as 25, which home connections block outgoing). New TLSA records are only published if they include it; otherwise, or if the server can't be reached, the published ones stay and the sync logs a warning. Removing all records is always allowed.

### Monitoring

`dane-check` runs daily on the mailserver: it connects to its own port 25 like a sender, hashes the key it gets, and compares it with the TLSA records through the server's DNSSEC-validating resolver.
On a mismatch, or when the records can't be resolved, it mails `postmaster@`. That mail is delivered locally, so it arrives while DANE blocks outside senders.

Run it by hand: `just remote <host> 'sudo systemctl start dane-check && systemctl status dane-check --no-pager'`.

The record computation and the parsing of `dig` output live in `dane.sh`, shared by `dane-check` and `just new-mail-tls-key`.
`checks.<system>.mailserver-dane` (part of `nix flake check`) tests them against a fixed key with an independently computed hash, and checks that key, CSR and certificate give the same record.

### Setting up

1. Generate the key in use and the next one, and commit the CSRs and `.tlsa` files:

   ```sh
   just new-mail-tls-key <host> 1
   just new-mail-tls-key <host> 2
   ```

1. `mailserver-dane = { tlsKey = 1; csrDir = "..."; };` in the host module, deploy the mailserver. It now serves key 1; without TLSA records, DANE senders still use normal STARTTLS.

1. Check that the served key is key 1 (the hash must equal `key-1.tlsa`). Port 465 serves the same certificate as 25, and home connections usually block outgoing 25:

   ```sh
   echo | openssl s_client -connect mail.example.com:465 -servername mail.example.com 2>/dev/null \
     | openssl x509 -noout -pubkey | openssl pkey -pubin -outform DER | sha256sum
   ```

1. Deploy homebase: the next sync publishes both records.

1. Check with [internet.nl](https://internet.nl/test-mail/): DANE existence, validity and rollover scheme.

### Rollover to the next key

For a planned change, or when the key in use may be compromised. The next key is already published, so no waiting is needed.

1. In one commit: `mailserver-dane.tlsKey = <N + 1>;` in the host module, `just new-mail-tls-key <host> <N + 2>`, and remove `key-<N>.*` (the guards refuse anything older than `tlsKey`).
1. Deploy the mailserver, check the served key (setting up, step 3).
1. Deploy homebase: key `N` drops out, `N + 2` is published.
1. Remove `mailserver/tls-key-<N>` from sops.

### When both keys are unusable

If the next key is lost or compromised too, there is no published key to switch to:

1. Delete both keys' files (`key-<N>.*`), deploy homebase. DANE senders fall back to normal STARTTLS once the records' TTL has passed (5 minutes).
1. Generate two new keys, switch `tlsKey` to the first, deploy the mailserver.
1. Deploy homebase: both new records are published.

### Second mailserver

Every mailserver has its own MX name and its own keys: `mailserver-dane` (with its own `csrDir`) in its host module, then `just new-mail-tls-key <other host> 1` and `2`, and its records under `_25._tcp.<its fqdn>` follow, declared by the mailserver module like the first one's.
Its MX name also goes into the MTA-STS policy's `mx` lines (with a new `id`) **before** its MX record is published.

## Backups

Every night the `backup` microVM pulls the state the mail modules declare (`backup-source.paths`: the mail, the DKIM keys, Radicale and a dump of Roundcube's database) over the tailnet (homebase's headscale state likewise, over the LAN) into the NAS dataset `TITAN/backups/<host>` (one per host, each its own NFS share limited to the VM). The vps can't reach the backups; TrueNAS snapshots each dataset, which is where older versions live. `BackupTooOld` fires when a host's last successful pull is over 36 h old.

The vps only lets the VM's key run `rrsync -ro` below `/run/backup-source`, which holds read-only bind mounts of those paths.

### Owners

The backup keeps every file's owner and group as numbers (`rsync --numeric-ids`), so a restore is a plain copy back with no `chown`, also onto a new machine. Two things make that work:

- **The NFS share maps root to root** (TrueNAS: Maproot User/Group = root). Only root may give a file to another user, so the VM writes as root. A dedicated backup user (Mapall) can't store owners: every file would belong to it, and owners would have to be restored by hand. It's no less safe: either way the VM can change everything in that one dataset and nothing else, and the snapshots are out of its reach.
- **Every owner has the same ID on every machine.** NixOS fixes most service users' IDs (`postgres` 71, `rspamd` 225) and the mailserver its `virtualMail` (5000); radicale's would be allocated per machine, so it is pinned in `inventory.ids`. A path added to `backup-source.paths` whose owner has no fixed ID needs one there too.

### Restoring

From a workstation, which holds the keys to both ends: the backup VM reads (it mounts the dataset, snapshots included, and has passwordless sudo, unlike the NAS' admin), the vps writes. Neither gets a credential for the other (no forwarded agent), and the backup VM still can't write to the vps. tar runs as root on both ends, so the owners are read and written as the numbers they are stored as. The source is the latest copy or a snapshot (`.zfs/snapshot/<name>/...`, e.g. `from .zfs/snapshot/<name>/vmail`):

```sh
from() { ssh backup sudo tar -C "/backups/vps/$1" -cf - .; }
to() { ssh vps "sudo mkdir -p '$1' && sudo tar -C '$1' --numeric-owner -xpf -"; }

# A whole machine (e.g. after a reinstall), with its services stopped:
from vmail | to /var/vmail
# A single mailbox next to the current mail: to a scratch directory, then imported into a folder, so nothing current is overwritten.
# The mail is in mail/ of the user's directory (Maildir++: the inbox at its top, each folder a .Name directory beside it);
# from mail/.<Folder> instead restores just that folder.
from vmail/<domain>/<user>/mail | to /tmp/restore
ssh vps sudo doveadm import -u <address> -s maildir:/tmp/restore Restored all
ssh vps sudo rm -r /tmp/restore
```

Roundcube's database: `zcat roundcube.sql.gz | sudo -u postgres psql roundcube` into an empty database.

## Checking

After every change:

- [internet.nl mail test](https://internet.nl/test-mail/) for every domain (DANE details, IPv6, DNSSEC, certificate),
- [MECSA](https://mecsa.jrc.ec.europa.eu) (also MTA-STS),
- a test mail to Gmail and Outlook, checking `spf=pass dkim=pass dmarc=pass` in the headers,
- the TLS reports in the [reports mailbox](#reports).

## References

- [simple-nixos-mailserver setup guide](https://nixos-mailserver.readthedocs.io/en/latest/setup-guide.html)
- [simple-nixos-mailserver autodiscovery](https://nixos-mailserver.readthedocs.io/en/latest/autodiscovery.html)
- [RFC 7672: SMTP security via opportunistic DANE TLS](https://www.rfc-editor.org/rfc/rfc7672)
- [RFC 8461: MTA-STS](https://www.rfc-editor.org/rfc/rfc8461)
- [RFC 8460: SMTP TLS Reporting](https://www.rfc-editor.org/rfc/rfc8460)
- [Spamhaus CSS (IPv6 listings per /64)](https://www.spamhaus.org/css/)
- [NixOS ACME: `csr`/`csrKey`](https://search.nixos.org/options?query=security.acme.certs.%3Cname%3E.csr)
