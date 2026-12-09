# DNS

The public DNS zones (on Cloudflare) are generated from this flake and synced with [octodns](https://github.com/octodns/octodns).
Records are not written in one big list: the modules that need them declare them, on whichever host they run, e.g. the mailserver its MX, SPF, DMARC and MTA-STS records for every mail domain.

Everything is in `modules/system/modules/dns/`:

- `zones.nix`: `nixosModules.dns-zones`, the `dns.zones` option, which any module on any host can add records to.
- `sync.nix`: `nixosModules.dns-sync`, on homebase; collects the records of **all** `nixosConfigurations`, generates the octodns config and syncs the managed zones; derives the CAA records. Also the blocky allowlist for the IP lookup and `checks.<system>.dns-zones`, which validates every declared zone offline (`nix flake check`).

## Records

```nix
dns.zones."example.com" = {
  "@".MX.values = [ { preference = 10; exchange = "mail.example.com."; } ]; # "@" (or "") is the apex
  mail.A.values = [ "1.2.3.4" ];
  _dmarc.TXT.values = [ "v=DMARC1; p=reject" ];
  www.CNAME = { value = "example.com."; ttl = 3600; };
  shop.A = { values = [ "1.2.3.4" ]; octodns.cloudflare.proxied = true; };
};
```

- Values are in [octodns' format](https://github.com/octodns/octodns/blob/main/docs/records.md): strings, or attribute sets for MX, SRV, CAA, TLSA, ...
  ALIAS, CNAME and DNAME take one `value` instead (as in octodns): different targets for the same name from different modules are a conflict.
- TXT values are written as they appear in DNS, `;` included.
- Without `ttl` the record uses Cloudflare's automatic TTL.
- Values for the same name and type from different modules or hosts are combined (duplicates removed), so several modules can add TXT values to the apex.
- CAA records are not written by hand: `dns-sync` adds `0 issue "<CA>"` for the ACME certificates of every host, at the apex of the longest declared or managed zone containing the certificate's name, derived from the certificate's ACME server. An ACME server without a known CAA identity fails evaluation; add it to the table in `modules/system/modules/dns/sync.nix`.
- Names with dots (`_imaps._tcp`, `mail._domainkey`) need quotes.

## Managed zones

`dns.sync.zones` on homebase lists the zones it manages:

- In a managed zone, Cloudflare is made to match the declared records exactly: **records that aren't declared are deleted**.
- Records for zones that aren't managed are ignored, so modules can declare them ahead of time.
- Never touched: `_acme-challenge` (ACME DNS-01 validations write these while they run) and the apex NS records (Cloudflare's).
- octodns refuses plans that update or delete more than 30% of a zone with at least 10 records, against a broken config emptying a zone.

## Dynamic DNS

An A value `{ dynamic = true; }` stands for the current public IPv4 of the host running `dns-sync`; it can sit next to static addresses:

```nix
dns.zones."example.com".www.A.values = [ { dynamic = true; } ];                  # automatic TTL
dns.zones."example.com".www.A = { values = [ "198.51.100.7" { dynamic = true; } ]; ttl = 60; };
```

The reverse proxy uses it for every public vhost. Only the host running `dns-sync` may declare dynamic values (an assertion checks).

The zone files carry a placeholder (`192.0.2.1`) and mark the record, so they validate offline. On every run, the `DynamicIpv4` processor (`modules/system/modules/dns/octodns/dns_sync.py`) looks the IP up **once** via `api.ipify.org` (allowlisted in blocky), puts it in place of the placeholder and drops the mark.
A failed lookup aborts the run before anything is written.
The lookup runs where `dns-sync` runs: `just dns` away from home plans the wrong IP.

## Running

```sh
just dns              # plan: what a sync would change, writes nothing
just dns validate     # check the config and records offline
just dns dump krsnik.at ./dump   # the zone as it is on Cloudflare, in octodns' format
```

`just dns plan --force` (or `apply --force`) goes past the safety thresholds, for a planned migration whose plan you have read.

`just dns` decrypts the Cloudflare token from `secrets/hosts/homebase.sops.yaml` and runs locally.
On homebase, `dns-sync.service` runs every 5 minutes by default (`dns.sync.interval`; the dynamic record must follow an IP change quickly): it only logs the plan until `dns.sync.apply = true;`, then it writes.

## Adding a zone

1. Declare its records (in the modules that own them, or the host module for one-offs).
1. `just dns dump <zone> ./dump` and compare: every record on Cloudflare that should stay must be declared.
1. Add the zone to `dns.sync.zones`, `just dns` until the plan only shows changes you intend.
1. Deploy homebase; with `apply` on, the next run applies the plan.

## Outside state

Not in the flake, set by hand:

| What | Where |
| --------------------------------------------- | ----------------------------- |
| delegation to Cloudflare's nameservers, DS record (DNSSEC) | registrar |
| DNSSEC on, Universal SSL off (see [Mailserver](mailserver.md#cloudflare)) | Cloudflare zone settings |
| API token: Zone → DNS → Edit, for the managed zones | Cloudflare dashboard, then `secrets/hosts/homebase.sops.yaml` (`cloudflare-api-key`) |
| reverse DNS (PTR) of the servers' IPs | hosting providers |
| DKIM public keys (generated by the mailserver) | host module of the mailserver |

Records that depend on outside state say so in a comment next to them.

## References

- [octodns](https://github.com/octodns/octodns), [record types](https://github.com/octodns/octodns/blob/main/docs/records.md)
- [octodns-cloudflare](https://github.com/octodns/octodns-cloudflare)
