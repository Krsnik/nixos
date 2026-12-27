# Mailserver

Two machines: the **mailserver** at home holds everything, the **relay** on the vps has the static IP and its PTR record.

- `modules/system/configuration/server/mailserver.nix`: the mailserver, [simple-nixos-mailserver](https://nixos-mailserver.readthedocs.io/) (Postfix, Dovecot, rspamd): accounts, aliases, spam filter.
- `modules/system/hosts/server/hypervisor/services/mail.nix`: the microVM it runs in, with Radicale and Roundcube: its volume, the DKIM and autodiscovery records.
- `modules/system/configuration/server/mail-relay.nix`: the relay, plain Postfix (simple-nixos-mailserver has no relay mode): MX, SPF, MTA-STS.
- `modules/system/modules/mailserver-dane/`: DANE, the module and its shell helpers (`dane.sh`), on the relay.
- The host module (`modules/system/hosts/server/vps/vps.nix`): everything that only applies to that machine, like its TLS key number or turning off IPv6 because of its provider.

The examples use `example.com` as the mail domain, `mx.example.com` as the relay (MX), `mail.example.com` as the mailserver, `1.2.3.4` as the relay's IPv4 and `<host>` as its name in `nixosConfigurations`.
All DNS records are "DNS only" when the zone is on Cloudflare; mail can't be proxied.

## Relay and mailserver

| | Relay (vps) | Mailserver (`mail` microVM) |
| --- | --- | --- |
| Name | `mx.krsnik.at`, the MX | `mail.krsnik.at`, what clients connect to (465, 993) |
| Web | redirects to the webmail | `webmail.krsnik.at`, `cal.krsnik.at` (through homebase) |
| Holds | mail on its way | mailboxes, accounts, DKIM keys, calendars, contacts |

Mail comes in on the relay's port 25 and goes on over the tailnet to port 25 at home. Outgoing mail goes from home to the relay's port 2525, which only the mailserver may use, and from there to the recipient.

What keeps mail from getting lost:

- **Home is down:** mail waits in the relay's queue for 30 days (`mail-relay.queueLifetime`), and is retried at least every 15 minutes. `PostfixMailDelayed` fires after 3 hours.
- **Home refuses a mail:** the relay keeps it in the queue as well (`soft_bounce`) instead of bouncing it. `PostfixMailDelayed` fires here too: fix the mailserver, then `sudo postqueue -f` on the vps.
- **Spam is never refused**, as the relay has accepted it already: it goes to Junk, whatever its score.
- **The relay takes smaller mails (20 MiB) than the mailserver (21 MiB)**, so none gets stuck because of the headers added on the way.
- **The mailserver's queue is on its volume**, which its services need to start: without the NAS nothing is accepted at home, and the relay keeps it.

`checks.<system>.mail-relay` tests the first two in VMs.

Postfix has one queue lifetime, so an outgoing mail whose recipient's server can't be reached also only bounces after 30 days; until then the alert is the sign. Mail that waits on the vps is on the hoster's disk, unencrypted.

## Moving the mailserver home

Once, in one sitting. Clients keep `mail.krsnik.at`, which moves to home; the vps becomes `mx.krsnik.at`. The vps keeps its old state on disk (`/persist`), so until the cleanup the way back is its previous generation; what arrived meanwhile is then at home. That also takes the previous homebase generation (DNS) and the old PTR record.

1. TrueNAS: zvol `mail` (100 GiB, sparse; the state was 2 GB when it moved) and its NVMe-oF target, `mkfs.ext4 -U` with the UUID from `mail.nix`, a snapshot task. Router: static lease `02:00:00:00:00:17` → `10.0.0.186`, but no port forwards yet: until the mail is copied, clients away from home should find nothing rather than an empty mailbox.

1. `just generate-secrets mail`, the printed keys into `modules/inventory.nix`, `just secrets-sync`, the NVMe-oF keys into TrueNAS. Then the password hashes:

   ```sh
   sops decrypt --extract '["mailserver"]' --output-type json secrets/hosts/vps.sops.yaml | jq 'with_entries(select(.key | contains("@")))' | sops set --value-stdin secrets/services/mail.sops.yaml '["mailserver"]'
   sops decrypt --extract '["radicale"]' --output-type json secrets/hosts/vps.sops.yaml | sops set --value-stdin secrets/services/mail.sops.yaml '["radicale"]'
   sops decrypt --extract '["mailserver"]' --output-type json secrets/services/mail.sops.yaml | jq keys   # all 9 accounts
   ```

1. `just mail-tls-csrs vps`: the certificate requests for the relay's new name, with the same keys (the vps doesn't build without it).

1. Take a last backup of the vps, while the backup VM still exists: `ssh backup sudo systemctl start backup-pull-vps` (returns when it is done, an error means it failed). Then `ssh vps sudo systemctl stop nginx` (webmail and calendars are away from here on), and leave it stopped until the vps is deployed: it serves the MTA-STS policy with the old MX name,
   which senders would otherwise keep for a day as if it were the new one, and hold their mail. Without it they retry.

1. Deploy **homebase** (the tailnet policy, the names), then `just new-tailnet-keys`, then deploy **hypervisor**.
   Compare `tailscale ip -4` on the VM with `inventory.mail.tailnetIp`; if it differs, correct it and deploy hypervisor again.

1. Stop mail on the vps (senders retry for days) and copy the state over the empty one the VM created. tar matches owners by name:

   ```sh
   ssh vps 'sudo systemctl stop postfix dovecot rspamd redis-rspamd postsrsd radicale phpfpm-roundcube && sudo systemctl start postgresqlBackup-roundcube'
   ssh mail 'sudo systemctl stop postfix dovecot rspamd redis-rspamd postsrsd radicale phpfpm-roundcube'
   copy() { ssh mail "sudo find /mnt/services/mail/$2 -mindepth 1 -delete" && ssh vps "sudo tar -C $1 -cf - ." | ssh mail "sudo tar -C /mnt/services/mail/$2 -xpf -"; }
   # Merged, not replaced: the services at home (alerts, forgejo, ...) already deliver to the new mailserver.
   ssh vps 'sudo tar -C /var/vmail -cf - .' | ssh mail 'sudo tar -C /mnt/services/mail/vmail -xpf -'
   copy /var/dkim dkim
   copy /var/lib/postsrsd postsrsd
   copy /var/lib/rspamd rspamd
   copy /var/lib/redis-rspamd redis-rspamd
   copy /var/lib/radicale radicale
   copy /var/lib/roundcube roundcube
   copy /var/backup/postgresql roundcube-dump
   ssh mail 'sudo -u postgres sh -c "dropdb roundcube && zcat /var/backup/postgresql/roundcube.sql.gz | psql -q"'
   ```

1. Compare before going on, as a copy can break off unnoticed: the VM may have a few mails more, the calendar files must be the same number, and the DKIM keys the old ones (new ones fail DMARC):

   ```sh
   for h in vps mail; do ssh $h 'sudo find /var/vmail -type f -path "*/cur/*" -o -type f -path "*/new/*" | wc -l; sudo find /var/lib/radicale -type f | wc -l; sudo sh -c "sha256sum /var/dkim/*.key"'; done
   ```

1. Restart the VM, so everything starts from the copied state, and check `systemctl --failed` and the login on `webmail.krsnik.at`. Then deploy the **vps**: it is the relay from here on.
   At Gandi, set the PTR record of its IP to `mx.krsnik.at`.

1. Router: forward TCP 465 and 993 to `10.0.0.186`. Mail clients keep their settings and connect to home.

1. `just dns apply` publishes the TLSA records of the new name, which wait until the vps serves the key. Check: a mail in and out ([Checking](#checking)), `sudo systemctl start dane-check` on the vps, `sudo postqueue -p` on both, a calendar. Then stop the VM, send a mail from outside, start it: the mail arrives within 15 minutes.

1. After some weeks: delete the old state on the vps (`/persist/var/vmail`, `dkim`, `lib/{radicale,roundcube,postgresql,rspamd,redis-rspamd,postsrsd,dovecot}`, `backup/postgresql`) and Gandi's old snapshots, and `sops unset` the accounts' and Radicale's hashes in `secrets/hosts/vps.sops.yaml`.

## Host requirements

For the relay:

- Port 25 open in both directions (many providers block it until asked).
- An IPv4 that is on no blocklist, see [Spamhaus](https://check.spamhaus.org).
- rDNS (PTR) of the IP set to the relay's name (`mx.example.com`), at the hosting provider.
- IPv6 only with a /64 (or more) routed to this server alone, see [IPv6](#ipv6).

## DNS records

The relay (DKIM and autodiscovery: the mailserver) declares these records for every domain in `mailserver.domains` (see [DNS](dns.md)); the tables show what ends up in each zone.
For zones that `dns-sync` doesn't manage yet, they still have to be set by hand.

For the domain the mailserver is named after (`example.com`):

| Name | Type | Content | Purpose |
| ----------------- | ---- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| `mx` | A | `1.2.3.4` | the relay |
| `mail` | A | home's current IP (dynamic) | the mailserver, for clients |
| `@` | MX | `10 mx.example.com.` | where mail for the domain goes |
| `@` | TXT | `v=spf1 mx -all` | only the MX may send for the domain |
| `mail._domainkey` | TXT | `v=DKIM1; k=rsa; p=<public key>` | DKIM, see [DKIM](#dkim) |
| `_dmarc` | TXT | `v=DMARC1; p=reject; ... rua=mailto:dmarc@example.com` | DMARC, see [Reports](#reports) |
| `@` | CAA | `0 issue "letsencrypt.org"` | only Let's Encrypt may issue certificates (from the ACME config, see [DNS](dns.md#records)) |
| `_smtp._tls` | TXT | `v=TLSRPTv1; rua=mailto:tlsrpt@example.com` | TLS reports, see [TLS-RPT](#tls-rpt) |
| `mta-sts` | A | `1.2.3.4` | serves the MTA-STS policy |
| `_mta-sts` | TXT | `v=STSv1; id=<policy hash>` | turns MTA-STS on, see [MTA-STS](#mta-sts) |
| `_25._tcp.mx` | TLSA | `3 1 1 <hash>`, one per key from `tlsKey` on | DANE, see [DANE](#dane) |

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

Every other domain in `mailserver.domains` uses the **same** names: MX and the MTA-STS policy point to `mx.example.com`, SRV records to `mail.example.com`, not to names in the other domain.
The certificate only covers the mailserver's own name, and MTA-STS and DANE check exactly that name.

Per additional domain: MX, SPF, DKIM (its own key), DMARC, CAA, `_smtp._tls`, `mta-sts` A and `_mta-sts` TXT, pointing to that domain's own report addresses.
No TLSA records: they belong to the MX name, not to the domain.

### Cloudflare

With a CAA record in place, Cloudflare adds the CAs of its "Universal SSL" to the answer (Sectigo, DigiCert, Google, SSL.com), which weakens the record.
If no hostname in the zone is proxied, turn it off under SSL/TLS → Edge Certificates → Disable Universal SSL.

Cloudflare caches "no such record" for 30 minutes: a record queried before it existed can take that long to show up at public resolvers.
Check against the zone's own nameserver instead: `dig +short TXT _mta-sts.example.com @<ns>.ns.cloudflare.com`.

## DKIM

The key is generated on the mailserver in `/var/dkim`; its public half is declared in `mail.nix`. The DNS record is in `/var/dkim/example.com.mail.txt`:

```txt
mail._domainkey IN TXT "v=DKIM1; k=rsa; s=email; p=<public-key>" ; ----- DKIM mail for example.com
```

## Accounts

Passwords are bcrypt hashes in `secrets/services/mail.sops.yaml` (`mailserver/<address>/hashedPassword`):

```sh
nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
```

Renaming an account moves its mailbox:

1. Rename the secret in sops (the hash stays, so does the password):

   ```sh
   h=$(sops decrypt --extract '["mailserver"]["old@example.com"]["hashedPassword"]' secrets/services/mail.sops.yaml)
   sops set secrets/services/mail.sops.yaml '["mailserver"]["new@example.com"]["hashedPassword"]' "$(jq -n --arg v "$h" '$v')"
   sops unset secrets/services/mail.sops.yaml '["mailserver"]["old@example.com"]'
   ```

1. Rename the account in `mailserver.nix`, keep the old address as an alias if it is published anywhere, deploy.

1. Move the mailbox before mail creates the new one:

   ```sh
   just remote mail 'sudo systemctl stop postfix dovecot \
     && test ! -e /var/vmail/example.com/new \
     && sudo mv /var/vmail/example.com/old /var/vmail/example.com/new; \
     sudo systemctl start dovecot postfix'
   ```

1. Update every client that logs in: Dovecot only accepts the account name, not its aliases.

## Reports

`reports@example.com` collects machine-generated reports, read by [dmarc-report-viewer](https://github.com/cry-inc/dmarc-report-viewer) (a microvm on the hypervisor, `mail-reports.nix`, behind `mail-reports.example.com`), which handles DMARC and SMTP TLS reports from one mailbox.
The addresses in DNS are aliases of it, one per protocol and domain: `dmarc@<domain>` for DMARC, `tlsrpt@<domain>` for TLS-RPT.

## IPv6

The relay has no AAAA record when its provider hands out addresses from a /64 shared with other customers (Gandi Cloud does).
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

`mail-relay.nix` serves the policy at `https://mta-sts.<domain>/.well-known/mta-sts.txt` for every domain in `mailserver.domains`:

```txt
version: STSv1
mode: enforce
mx: mx.example.com
max_age: 86400
```

| Line | Meaning |
| --------- | ------------------------------------------------------------------------------------------------------------------- |
| `mode` | `enforce`: no TLS, no delivery (the sender retries, then bounces). `testing`: deliver and only report. `none`: off. |
| `mx` | MX names senders may deliver to; must match the MX records and the certificate. |
| `max_age` | how long senders cache the policy, in seconds. Raise to `604800` (a week) once it has run cleanly. |

The `_mta-sts` TXT record turns it on. Its `id` (up to 32 letters and digits) tells senders whether the policy changed; without a new `id` they keep the cached one until `max_age` runs out.
`mail-relay.nix` derives it from the policy (the first 20 hex digits of its SHA-256), so it changes exactly when the policy does.

Setting up, in this order (the certificate needs the A record, a failed certificate makes deploy-rs roll back):

1. `mta-sts` A record for every domain.
1. Deploy.
1. Check: `curl https://mta-sts.example.com/.well-known/mta-sts.txt`.
1. `_mta-sts TXT "v=STSv1; id=<policy hash>"` for every domain (generated, see [DNS](dns.md)).

Changing the policy: change it in `mail-relay.nix` and deploy; the `id` follows (by hand in zones `dns-sync` doesn't manage).
Rolling back: `mode: none`, deploy. Senders that don't check the `id` drop the old policy within `max_age`.

## TLS-RPT

`_smtp._tls TXT "v=TLSRPTv1; rua=mailto:tlsrpt@<domain>"`: large senders (Google, Microsoft, ...) send a daily report about TLS connections to the domain, successful and failed, with reasons.
Works without MTA-STS and DANE, and is the early warning for both: a failing certificate or TLSA record shows up here before people notice bounces.
Reports arrive in the [reports mailbox](#reports).

## DANE

### What it does

`_25._tcp.mx.example.com TLSA 3 1 1 <hash>`, signed with DNSSEC, tells sending servers that `mx.example.com` must be reached over TLS and that its key has this hash.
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

Each MX has numbered keys:

- private key: `mailserver/tls-key-<N>` in `secrets/hosts/<host>.sops.yaml`,
- CSR (public): `<csrDir>/key-<N>.csr`, next to the host module (e.g. `modules/system/hosts/server/vps/tls/`),
- in the host module: `mailserver-dane = { tlsKey = <N>; csrDir = "<path from the project root>"; };`.

`just new-mail-tls-key <host> <N>` generates a key, stores it in sops and writes the CSR and the record data (`key-<N>.tlsa`). It refuses to replace an existing key.
`checks.<system>.mailserver-dane` verifies that every `key-<N>.tlsa` belongs to the CSR next to it.

The key only changes when `tlsKey` changes, which is a rollover.

### The TLSA records

The relay module declares `_25._tcp.<MX name> TLSA` for every key from `tlsKey` on that has a `key-<N>.tlsa`: the key in use and the prepared next one.
Older keys drop out once `tlsKey` has moved past them. `dns-sync` publishes them from **homebase's deployed** configuration, so a change reaches DNS when homebase is deployed, not vps.

The order is what keeps mail flowing: a record must never point only at keys the server doesn't serve.
So vps (the served key) is deployed **before** homebase (the published records) whenever `tlsKey` moves.

Guards, because a wrong record locks DANE senders out:

- **Key files** (both hosts refuse to evaluate otherwise): every `key-<N>.csr` has its `.tlsa` and vice versa, `key-<tlsKey>` exists, at least one next key exists, and nothing below `tlsKey` is left. Numbers only go up: `just new-mail-tls-key` refuses numbers below `tlsKey`, so a retired key can't come back.
- **Deploy order** (`DaneGuard` in `modules/system/modules/dns/octodns/dns_sync.py`): before publishing, the sync reads the key the mailserver serves (on port 443, same certificate as 25, which home connections block outgoing). New TLSA records are only published if they include it; otherwise, or if the server can't be reached, the published ones stay and the sync logs a warning. Removing all records is always allowed.

### Monitoring

`dane-check` runs daily on the mailserver: it connects to its own port 25 like a sender, hashes the key it gets, and compares it with the TLSA records through the server's DNSSEC-validating resolver (unsigned records don't count). It also checks the certificate's name and expiry.
On a mismatch, or when the records can't be resolved, it mails `postmaster@`. That mail goes straight home, so it arrives while DANE blocks outside senders.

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

1. Check that the served key is key 1 (the hash must equal `key-1.tlsa`). Port 443 serves the same certificate as 25, and home connections usually block outgoing 25:

   ```sh
   echo | openssl s_client -connect mx.example.com:443 -servername mx.example.com 2>/dev/null \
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

## Backups

The VM's volume (zvol `mail`) and its TrueNAS snapshots hold everything: mail, DKIM keys, SRS secret, calendars and Roundcube with a nightly database dump. There is no copy outside the NAS.

### Restoring

A folder or mailbox: clone the snapshot on TrueNAS, copy the user's `vmail/<domain>/<user>/mail` from it to a scratch directory on the VM, and import it next to the current mail.
It is a Maildir++: the inbox at its top, each folder a `.Name` directory beside it.

```sh
sudo doveadm import -u <address> -s maildir:/tmp/restore/mail Restored all
sudo rm -r /tmp/restore
```

Everything: stop the VM and roll the zvol back to the snapshot. Mail that arrived since then is lost, so copy the newer `vmail` off first.

The vps itself is no longer backed up: it holds only the queue. Mail from before the move is also in the NAS dataset `TITAN/backups/vps`; delete it and its snapshot task once nobody needs it.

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
