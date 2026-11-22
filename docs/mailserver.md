# Mailserver

The mailserver is [simple-nixos-mailserver](https://nixos-mailserver.readthedocs.io/) (Postfix, Dovecot, rspamd) with Radicale and Roundcube.

- `modules/system/configuration/server/mailserver.nix`: the service, the same on every mailserver: accounts, aliases, MTA-STS.
- The host module (e.g. `modules/system/hosts/server/vps/vps.nix`): everything that only applies to that machine, like turning off IPv6 because of its provider.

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

| Name              | Type | Content                                                | Purpose                                                                                     |
| ----------------- | ---- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| `mail`            | A    | `1.2.3.4`                                              | the mailserver                                                                              |
| `@`               | MX   | `10 mail.example.com.`                                 | where mail for the domain goes                                                              |
| `@`               | TXT  | `v=spf1 mx -all`                                       | only the MX may send for the domain                                                         |
| `mail._domainkey` | TXT  | `v=DKIM1; k=rsa; p=<public key>`                       | DKIM, see [DKIM](#dkim)                                                                     |
| `_dmarc`          | TXT  | `v=DMARC1; p=reject; ... rua=mailto:dmarc@example.com` | DMARC, see [Reports](#reports)                                                              |
| `@`               | CAA  | `0 issue "letsencrypt.org"`                            | only Let's Encrypt may issue certificates (from the ACME config, see [DNS](dns.md#records)) |
| `_smtp._tls`      | TXT  | `v=TLSRPTv1; rua=mailto:tlsrpt@example.com`            | TLS reports, see [TLS-RPT](#tls-rpt)                                                        |
| `mta-sts`         | A    | `1.2.3.4`                                              | serves the MTA-STS policy                                                                   |
| `_mta-sts`        | TXT  | `v=STSv1; id=<policy hash>`                            | turns MTA-STS on, see [MTA-STS](#mta-sts)                                                   |

Autodiscovery, so mail clients find the server:

| Name                | Type | Content                     |
| ------------------- | ---- | --------------------------- |
| `_submissions._tcp` | SRV  | `5 0 465 mail.example.com.` |
| `_submission._tcp`  | SRV  | `5 0 587 mail.example.com.` |
| `_imaps._tcp`       | SRV  | `5 0 993 mail.example.com.` |
| `_imap._tcp`        | SRV  | `5 0 143 mail.example.com.` |

DNSSEC must be on for the zone.

### Additional domains

Every other domain in `mailserver.domains` uses the **same** mailserver name: MX, SRV records and the MTA-STS policy point to `mail.example.com`, not to `mail.<other domain>`.
The certificate only covers the mailserver's own name, and MTA-STS checks exactly that name.

Per additional domain: MX, SPF, DKIM (its own key), DMARC, CAA, `_smtp._tls`, `mta-sts` A and `_mta-sts` TXT, pointing to that domain's own report addresses.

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
   h=$(sops decrypt --extract '["mailserver"]["old@example.com"]["hashedPassword"]' secrets/<host>.sops.yaml)
   sops set secrets/<host>.sops.yaml '["mailserver"]["new@example.com"]["hashedPassword"]' "$(jq -n --arg v "$h" '$v')"
   sops unset secrets/<host>.sops.yaml '["mailserver"]["old@example.com"]'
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

`reports@example.com` collects machine-generated reports, read by [dmarc-report-viewer](https://github.com/cry-inc/dmarc-report-viewer) (on the NAS, behind `mail-reports.example.com`), which handles DMARC and SMTP TLS reports from one mailbox.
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
Protects from the second delivery on: the sender has to fetch and cache the policy first.

`mailserver.nix` serves the policy at `https://mta-sts.<domain>/.well-known/mta-sts.txt` for every domain in `mailserver.domains`:

```txt
version: STSv1
mode: enforce
mx: mail.example.com
max_age: 86400
```

| Line      | Meaning                                                                                                             |
| --------- | ------------------------------------------------------------------------------------------------------------------- |
| `mode`    | `enforce`: no TLS, no delivery (the sender retries, then bounces). `testing`: deliver and only report. `none`: off. |
| `mx`      | MX names senders may deliver to; must match the MX records and the certificate.                                     |
| `max_age` | how long senders cache the policy, in seconds. Raise to `604800` (a week) once it has run cleanly.                  |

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
Works without MTA-STS, and is its early warning: a failing certificate shows up here before people notice bounces.
Reports arrive in the [reports mailbox](#reports).

## Checking

After every change:

- [internet.nl mail test](https://internet.nl/test-mail/) for every domain (IPv6, DNSSEC, certificate),
- [MECSA](https://mecsa.jrc.ec.europa.eu) (also MTA-STS),
- a test mail to Gmail and Outlook, checking `spf=pass dkim=pass dmarc=pass` in the headers,
- the TLS reports in the [reports mailbox](#reports).

## References

- [simple-nixos-mailserver setup guide](https://nixos-mailserver.readthedocs.io/en/latest/setup-guide.html)
- [simple-nixos-mailserver autodiscovery](https://nixos-mailserver.readthedocs.io/en/latest/autodiscovery.html)
- [RFC 8461: MTA-STS](https://www.rfc-editor.org/rfc/rfc8461)
- [RFC 8460: SMTP TLS Reporting](https://www.rfc-editor.org/rfc/rfc8460)
- [Spamhaus CSS (IPv6 listings per /64)](https://www.spamhaus.org/css/)
