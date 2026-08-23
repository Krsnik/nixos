# Mailserver

## Imperative Setup

### DNS

Set the following DNS records:

```txt
mail 10800 IN A 1.2.3.4
mail 10800 IN AAAA ::1

@ 10800 IN MX 10 mail.example.com.

@ 10800 IN TXT "v=spf1 a:mail.example.com -all"
_dmarc 10800 IN TXT "v=DMARC1; p=none"

mail._domainkey 10800 IN TXT "v=DKIM1; p=<public-key>
```

Replace `example.com` with your domain and `1.2.3.4` with your IPv4 and `::1` is your IPv6.
`<public-key>` can be found by doing on the mailserver in the following file `/var/dkim/example.com.mail.txt`.
This will result in an output looking like this:

```txt
mail._domainkey IN TXT "v=DKIM1; k=rsa; s=email; p=<public-key>" ; ----- DKIM mail for domain.tld
```

Additionally you can also set these DNS records to enable [autodiscovery](https://nixos-mailserver.readthedocs.io/en/latest/autodiscovery.html):

```txt
_submission._tcp 3600 IN SRV 5 0 587 mail.example.com.
_submissions._tcp 3600 IN SRV 5 0 465 mail.example.com.
_imap._tcp 3600 IN SRV 5 0 143 mail.example.com.
_imaps._tcp 3600 IN SRV 5 0 993 mail.example.com.
```

#### rDNS

Add a `rDNS` entry for `mail.example.com` at your hosting provider
This will make make the email more trustworthy and prevent being filtered out by a lot of spam filters.

#### Hash user login passwords

Create the password for the corresponding mail accounts:

```sh
nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
```

Set the result as `mailserver.loginAccounts.<user>.hashedPassword` in the `mailserver` config or add it to your sops config.

## References

- [Use this guide](https://nixos-mailserver.readthedocs.io/en/latest/setup-guide.html)
