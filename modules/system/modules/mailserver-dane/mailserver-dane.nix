{ inputs, self, ... }:
let
  dane = self.lib.rootPath "modules/system/modules/mailserver-dane/dane.sh";
in
{
  # Tests the DANE helpers against fixed answers; runs with `nix flake check`.
  perSystem =
    { lib, pkgs, ... }:
    let
      # The settings of every host using mailserver-dane.
      relays = lib.mapAttrsToList (_: host: host.config.mailserver-dane) (
        lib.filterAttrs (_: host: host.options ? mailserver-dane) self.nixosConfigurations
      );
      fqdns = lib.unique (map (relay: relay.fqdn) relays);
      csrDirs = lib.unique (map (relay: "${self}/${relay.csrDir}") relays);
      # A fixed P-256 public key and the SHA-256 of its DER encoding, computed without openssl (base64 -d | sha256sum).
      pubkey = pkgs.writeText "pubkey.pem" ''
        -----BEGIN PUBLIC KEY-----
        MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEeEM7SFjGYOv2k1/x9ru1nuSbNFnI
        2RphppGDfgccKvFMGsJnTkUtwSPtjP4fuKsF42EFU6yIoJFzXdj+kqVbkg==
        -----END PUBLIC KEY-----
      '';
      pubkeyTlsa = "3 1 1 b6fa5082da5062b72e2d2dea64e998d2af70b6dc612ae0d83c327718f2efde46";
    in
    {
      checks.mailserver-dane =
        pkgs.runCommand "mailserver-dane" { nativeBuildInputs = [ pkgs.openssl ]; }
          ''
            source ${dane}
            eq() { [[ "$1" == "$2" ]] || { printf 'FAIL %s\n  got:      %s\n  expected: %s\n' "$3" "$1" "$2"; exit 1; }; }

            # dig output: split, uppercase, mixed record types.
            eq "$(printf '3 1 1 AB12 CD34\n2 1 1 00\n' | normalize_tlsa)" $'3 1 1 ab12cd34\n2 1 1 00' normalize_tlsa

            # Only DNSSEC-validated records count.
            answer() { printf ';; flags: qr rd ra%s; QUERY: 1, ANSWER: 1\n;_25._tcp.mx.\tIN\tTLSA\n_25._tcp.mx.\t300\tIN\tTLSA\t3 1 1 AB12 CD34\n' "$1"; }
            eq "$(answer ' ad' | validated_tlsa | normalize_tlsa)" "3 1 1 ab12cd34" "validated_tlsa, signed"
            eq "$(answer "" | validated_tlsa | normalize_tlsa)" "" "validated_tlsa, unsigned"

            # Selector 1 hashes the DER public key, not the PEM text or the certificate.
            eq "$(tlsa_of_pubkey < ${pubkey})" "${pubkeyTlsa}" tlsa_of_pubkey

            # The record is the same whether computed from the private key (just new-mail-tls-key),
            # from its CSR, or from a certificate issued for it (dane-check).
            for fqdn in ${lib.escapeShellArgs fqdns}; do
              openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out key.pem
              openssl req -new -key key.pem -subj "/CN=$fqdn" -out key.csr
              openssl x509 -req -in key.csr -key key.pem -days 1 -out cert.pem
              from_key=$(pubkey_of_key < key.pem | tlsa_of_pubkey)
              eq "$(pubkey_of_cert < cert.pem | tlsa_of_pubkey)" "$from_key" "$fqdn: certificate vs key"
              eq "$(openssl req -in key.csr -noout -pubkey | tlsa_of_pubkey)" "$from_key" "$fqdn: csr vs key"
            done

            # The published record data (key-<N>.tlsa) belongs to the key the CSR next to it was made for.
            shopt -s nullglob
            for csr in ${lib.concatMapStringsSep " " (dir: "${dir}/*.csr") csrDirs}; do
              eq "$(openssl req -in "$csr" -noout -pubkey | tlsa_of_pubkey)" "$(< "''${csr%.csr}.tlsa")" "$csr vs its .tlsa"
            done

            touch $out
          '';
    };

  flake = {
    # DANE (`_25._tcp.<fqdn> TLSA 3 1 1`) pins the public key of the mailserver's certificate. lego generates a new key
    # whenever a cert's ACME options change, so the key comes from sops instead and lego only ever gets it signed.
    # Each mailserver has its own numbered keys; changing `tlsKey` is a key rollover, see docs/mailserver.md.
    nixosModules.mailserver-dane =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.mailserver-dane;
        inherit (cfg) fqdn;
        secret = "mailserver/tls-key-${toString cfg.tlsKey}";

        # The key in use and every prepared one after it (key-<N>.tlsa, written by `just new-mail-tls-key`); a key
        # is published before it is served, and drops out once tlsKey has moved past it.
        dir = "${self}/${cfg.csrDir}";
        files = lib.attrNames (lib.optionalAttrs (builtins.pathExists dir) (builtins.readDir dir));
        numbersOf =
          suffix:
          map (file: lib.toInt (lib.removeSuffix suffix (lib.removePrefix "key-" file))) (
            lib.filter (file: lib.hasPrefix "key-" file && lib.hasSuffix suffix file) files
          );
        keys = lib.sort lib.lessThan (numbersOf ".tlsa");

        # A wrong record locks DANE senders out, so the key files must describe exactly: the key in use, at least
        # one prepared next key, nothing older (numbers only go up, a retired key can't come back) and no record
        # without its key. Without any key files nothing is published, which is safe.
        problems =
          lib.optional (
            lib.sort lib.lessThan (numbersOf ".csr") != keys
          ) "every key-<N>.csr needs its key-<N>.tlsa and vice versa"
          ++ lib.optionals (keys != [ ]) (
            lib.optional (lib.any (
              n: n < cfg.tlsKey
            ) keys) "keys below tlsKey ${toString cfg.tlsKey} must be removed"
            ++ lib.optional (!lib.elem cfg.tlsKey keys) "key-${toString cfg.tlsKey} (tlsKey) is missing"
            ++ lib.optional (
              !lib.any (n: n > cfg.tlsKey) keys
            ) "no next key after tlsKey ${toString cfg.tlsKey}"
          );
        problemsText = "mailserver-dane (${cfg.csrDir}): ${lib.concatStringsSep "; " problems}.";
      in
      {
        imports = [ inputs.sops-nix.nixosModules.sops ];

        options.mailserver-dane = {
          fqdn = lib.mkOption {
            type = lib.types.str;
            description = "The MX's name, whose certificate is pinned.";
          };

          postmaster = lib.mkOption {
            type = lib.types.str;
            description = "Address that gets a mail when the daily check (dane-check) fails.";
          };

          tlsKey = lib.mkOption {
            type = lib.types.ints.positive;
            description = "Number of the TLS key in use: `mailserver/tls-key-<N>` in the host's sops file and `<csrDir>/key-<N>.csr`.";
          };

          csrDir = lib.mkOption {
            type = lib.types.str;
            example = "modules/system/hosts/server/vps/tls";
            description = "Directory of this host's CSRs, relative to the project root. `just new-mail-tls-key` writes there too.";
          };

          tlsa = lib.mkOption {
            type = with lib.types; listOf attrs;
            readOnly = true;
            description = "TLSA record values (octodns format) for `_25._tcp.<fqdn>`: the key in use and the prepared ones.";
          };
        };

        config = {
          assertions = [
            {
              assertion = problems == [ ] && keys != [ ];
              message =
                if problems != [ ] then
                  problemsText
                else
                  "mailserver-dane: no keys yet, run `just new-mail-tls-key`.";
            }
          ];

          # Refused on the host publishing the records (dns-sync) too, not only on this one.
          mailserver-dane.tlsa =
            if problems != [ ] then
              throw problemsText
            else
              map (
                n:
                let
                  fields = lib.splitString " " (lib.trim (builtins.readFile "${dir}/key-${toString n}.tlsa"));
                in
                {
                  certificate_usage = lib.toInt (lib.elemAt fields 0);
                  selector = lib.toInt (lib.elemAt fields 1);
                  matching_type = lib.toInt (lib.elemAt fields 2);
                  certificate_association_data = lib.elemAt fields 3;
                }
              ) keys;

          security.acme.certs.${fqdn} = {
            # Let's Encrypt signs the name in the CSR, whatever the cert is called here.
            csr =
              let
                csr = self.lib.rootPath "${cfg.csrDir}/key-${toString cfg.tlsKey}.csr";
              in
              toString (
                pkgs.runCommand "key-${toString cfg.tlsKey}.csr" { nativeBuildInputs = [ pkgs.openssl ]; } ''
                  openssl req -in ${csr} -noout -text | grep -qE 'DNS:${lib.escapeRegex fqdn}(,|$)' || {
                    echo "${cfg.csrDir}: the CSR isn't for ${fqdn}, run: just mail-tls-csrs ${config.networking.hostName}" >&2
                    exit 1
                  }
                  cp ${csr} $out
                ''
              );
            csrKey = config.sops.secrets.${secret}.path;
          };

          sops.useSystemdActivation = true;
          sops.secrets.${secret} = {
            sopsFile = self.lib.rootPath "secrets/hosts/${config.networking.hostName}.sops.yaml";
            owner = "acme";
            restartUnits = [ "acme-${fqdn}.service" ];
          };

          # The key comes from sops, which (with systemd activation) is a unit of its own.
          systemd.services."acme-${fqdn}" = {
            wants = [ "sops-install-secrets.service" ];
            after = [ "sops-install-secrets.service" ];
          };

          # A key that no longer matches the TLSA records, or a certificate whose renewal keeps failing, breaks delivery
          # without telling anyone. Checks both daily on what Postfix serves and mails the postmaster.
          # The mail goes straight to the mailserver at home, so it arrives even while DANE blocks outside senders.
          systemd.services.dane-check = {
            startAt = "daily";
            # `systemctl start` waits for the result.
            serviceConfig.Type = "oneshot";
            path = with pkgs; [
              dig
              gawk
              openssl
            ];
            script = ''
              source ${dane}

              failed=0
              report() {
                failed=1
                ${config.services.postfix.package}/bin/sendmail -t <<EOF
              From: ${cfg.postmaster}
              To: ${cfg.postmaster}
              Subject: $1 on ${fqdn}

              $2
              EOF
              }

              # Unreachable is reported below (no valid certificate), not an abort under `set -e`.
              cert=$(served_cert ${fqdn}) || true

              # Renewal normally runs about 30 days ahead, so 14 days left means it has been failing for two weeks.
              if ! openssl x509 -noout -checkend $((14 * 24 * 3600)) <<< "$cert" >/dev/null; then
                report "Certificate expiring" "The certificate served on ${fqdn}:25 expires within 14 days ($(openssl x509 -noout -enddate <<< "$cert")).
              Its renewal (acme-order-renew-${fqdn}.service) is failing. Once it expires, MTA-STS senders and mail clients reject it."
              fi

              if [[ -n "$cert" ]] && ! openssl x509 -noout -checkhost ${fqdn} <<< "$cert" >/dev/null; then
                report "Certificate for another name" "The certificate served on ${fqdn}:25 isn't valid for ${fqdn}.
              MTA-STS senders (Gmail, Microsoft, ...) refuse to deliver until this is fixed."
              fi

              served=$(pubkey_of_cert <<< "$cert" | tlsa_of_pubkey)
              published=$(published_tlsa ${fqdn})
              grep -qxF "$served" <<< "$published" || report "DANE mismatch" "The key served on ${fqdn}:25 matches none of the TLSA records of _25._tcp.${fqdn}.
              DANE senders (Microsoft, Posteo, mailbox.org, GMX, ...) refuse to deliver until this is fixed.

              Served:    $served
              Published: ''${published:-none, or not validated by DNSSEC (senders ignore them then)}"

              exit $failed
            '';
          };
        };
      };
  };
}
