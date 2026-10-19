# Mailserver

## 1 Scope

This document describes the imperative steps needed to set up the mailserver, in addition to its NixOS configuration.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

### 3.1

**rDNS**

reverse DNS

PTR record that maps an IP address to a host name

## 4 DNS

### 4.1 Required records

The following DNS records shall be set:

```txt
mail 10800 IN A 1.2.3.4
mail 10800 IN AAAA ::1

@ 10800 IN MX 10 mail.example.com.

@ 10800 IN TXT "v=spf1 a:mail.example.com -all"
_dmarc 10800 IN TXT "v=DMARC1; p=none"

mail._domainkey 10800 IN TXT "v=DKIM1; p=<public-key>"
```

`example.com` is replaced with the domain, `1.2.3.4` with the IPv4 address and `::1` with the IPv6 address of the mailserver.

`<public-key>` is found on the mailserver in `/var/dkim/example.com.mail.txt`, which has the following form:

```txt
mail._domainkey IN TXT "v=DKIM1; k=rsa; s=email; p=<public-key>" ; ----- DKIM mail for domain.tld
```

### 4.2 Autodiscovery records

The following records may be set to enable autodiscovery \[2\]:

```txt
_submission._tcp 3600 IN SRV 5 0 587 mail.example.com.
_submissions._tcp 3600 IN SRV 5 0 465 mail.example.com.
_imap._tcp 3600 IN SRV 5 0 143 mail.example.com.
_imaps._tcp 3600 IN SRV 5 0 993 mail.example.com.
```

### 4.3 Reverse DNS

An rDNS entry for `mail.example.com` should be added at the hosting provider.
Without it, many spam filters reject or flag the mail.

## 5 Login passwords

Create a password hash for each mail account:

```sh
nix shell nixpkgs#mkpasswd -c mkpasswd -m bcrypt
```

The result is set as `mailserver.loginAccounts.<user>.hashedPassword` in the `mailserver` configuration or added to the sops configuration.

## Bibliography

[1] [Setup guide](https://nixos-mailserver.readthedocs.io/en/latest/setup-guide.html), Simple NixOS Mailserver

[2] [Autodiscovery](https://nixos-mailserver.readthedocs.io/en/latest/autodiscovery.html), Simple NixOS Mailserver
