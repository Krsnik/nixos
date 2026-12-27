# DANE helpers for `TLSA 3 1 1` records (DANE-EE, SubjectPublicKeyInfo, SHA-256).
# Sourced by dane-check, the mailserver-dane check (mailserver-dane.nix) and `just new-mail-tls-key`.
# Every function is a filter, stdin to stdout; only served_cert and published_tlsa touch the network.

# PEM private key -> its PEM public key.
pubkey_of_key() { openssl pkey -pubout; }

# PEM certificate (or a stream starting with one) -> its PEM public key.
pubkey_of_cert() { openssl x509 -noout -pubkey; }

# PEM public key -> the record data, `3 1 1 <sha256 of the DER SubjectPublicKeyInfo>`.
tlsa_of_pubkey() {
  printf '3 1 1 %s\n' "$(openssl pkey -pubin -outform DER | sha256sum | cut -d' ' -f1)"
}

# `dig +short TLSA` output -> one `<usage> <selector> <type> <hash>` per line; dig splits hashes and prints uppercase.
normalize_tlsa() {
  awk '{ data = ""; for (i = 4; i <= NF; i++) data = data $i; print $1, $2, $3, tolower(data) }'
}

# The certificate the SMTP server $1 presents after STARTTLS on port 25, as a sender sees it.
served_cert() { openssl s_client -starttls smtp -connect "$1:25" -servername "$1" </dev/null 2>/dev/null; }

# `dig +noall +comments +answer TLSA` output -> its records' data, only if the resolver validated them with DNSSEC (flag `ad`):
# senders ignore TLSA records without it.
validated_tlsa() {
  awk '/^;; flags:/ { ad = /[ ]ad[ ;]/ } ad && !/^;/ && $4 == "TLSA" { $1 = $2 = $3 = $4 = ""; print }'
}

# The TLSA records senders see for the SMTP server $1, through the (DNSSEC-validating) system resolver.
published_tlsa() { dig +adflag +noall +comments +answer TLSA "_25._tcp.$1" | validated_tlsa | normalize_tlsa; }
