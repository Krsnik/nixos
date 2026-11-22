{ self, ... }:
let
  dane = self.lib.rootPath "modules/system/modules/mailserver-dane/dane.sh";
in
{
  # Tests the DANE helpers against fixed answers; runs with `nix flake check`.
  perSystem =
    { lib, pkgs, ... }:
    let
      # The CSR directories of every host using mailserver-dane.
      csrDirs = lib.unique (
        lib.mapAttrsToList (_: host: "${self}/${host.config.mailserver-dane.csrDir}") (
          lib.filterAttrs (_: host: host.options ? mailserver-dane) self.nixosConfigurations
        )
      );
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

            # Selector 1 hashes the DER public key, not the PEM text or the certificate.
            eq "$(tlsa_of_pubkey < ${pubkey})" "${pubkeyTlsa}" tlsa_of_pubkey

            # The record is the same whether computed from the private key (just new-mail-tls-key),
            # from its CSR, or from a certificate issued for it (dane-check).
            openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out key.pem
            openssl req -new -key key.pem -subj /CN=mail.example.com -out key.csr
            openssl x509 -req -in key.csr -key key.pem -days 1 -out cert.pem
            from_key=$(pubkey_of_key < key.pem | tlsa_of_pubkey)
            eq "$(pubkey_of_cert < cert.pem | tlsa_of_pubkey)" "$from_key" "certificate vs key"
            eq "$(openssl req -in key.csr -noout -pubkey | tlsa_of_pubkey)" "$from_key" "csr vs key"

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
        fqdn = config.mailserver.fqdn;
        cfg = config.mailserver-dane;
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
        options.mailserver-dane = {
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
            csr = "${self.lib.rootPath "${cfg.csrDir}/key-${toString cfg.tlsKey}.csr"}";
            csrKey = config.sops.secrets.${secret}.path;
          };

          sops.secrets.${secret} = {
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
          # The mail is delivered locally, so it arrives even while DANE blocks outside senders.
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
              From: postmaster@${config.mailserver.systemDomain}
              To: postmaster@${config.mailserver.systemDomain}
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

              served=$(pubkey_of_cert <<< "$cert" | tlsa_of_pubkey)
              published=$(published_tlsa ${fqdn})
              grep -qxF "$served" <<< "$published" || report "DANE mismatch" "The key served on ${fqdn}:25 matches none of the TLSA records of _25._tcp.${fqdn}.
              DANE senders (Microsoft, Posteo, mailbox.org, GMX, ...) refuse to deliver until this is fixed.

              Served:    $served
              Published: ''${published:-none, or DNSSEC validation failed}"

              exit $failed
            '';
          };
        };
      };
  };
}
