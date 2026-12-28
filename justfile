alias fmt := format

default:
  @just --list

format: generate-topology
    nix run path:.#formatter.$(nix eval --raw --impure --expr builtins.currentSystem)

# Add or remove follows for nested inputs named like one of ours (exceptions: flake-edit.toml), then relock.
follow:
    nix flake lock path:.
    flake-edit --no-lock --non-interactive --no-cache --config flake-edit.toml follow
    nixfmt flake.nix
    nix flake lock path:. --offline

generate-topology:
    #!/usr/bin/env bash
    set -euo pipefail

    nix build path:.#topology.x86_64-linux.config.output
    rm -rf ./docs/topology
    mkdir -p ./docs/topology
    cp -r -a ./result/* ./docs/topology

remote HOSTNAME='' *COMMAND='':
    #!/usr/bin/env bash
    set -euo pipefail

    # Inventory entries with an IP (privateSubnets has none).
    hosts=$(nix eval --no-warn-dirty --raw path:.#inventory --apply 'x: builtins.concatStringsSep " " (builtins.filter (n: builtins.isAttrs x.${n} && x.${n} ? ip) (builtins.attrNames x))')

    print_help() {
        echo "Available hosts:"
        for node in $hosts; do echo "  $node"; done
    }

    if [[ -z '{{HOSTNAME}}' ]]; then
        print_help
        exit 0
    fi

    if [[ " $hosts " != *' {{HOSTNAME}} '* ]]; then
        echo "error: unknown host '{{HOSTNAME}}'" >&2
        echo "" >&2
        print_help >&2
        exit 1
    fi

    target=$(nix eval --no-warn-dirty --raw path:.#inventory.'{{HOSTNAME}}' --apply 'm: "${m.sshUser or "admin"}@${m.ip}"')
    ssh "$target" {{quote(COMMAND)}}

get-age-key HOSTNAME:
    just remote '{{HOSTNAME}}' cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age

# Generate the ssh host key of microvm NAME, run by HOST, into secrets/host-keys/NAME.sops.yaml (readable by you and HOST)
# and print its public key and age key for the inventory (`sshHostKey`, `age`).
new-microvm-host-key NAME HOST='hypervisor':
    #!/usr/bin/env bash
    set -euo pipefail

    # The name becomes part of the sops path, so keep it to characters that need no quoting.
    [[ '{{NAME}}' =~ ^[a-z0-9-]+$ ]] || {
        echo "error: '{{NAME}}' is not a valid microvm name: use only lowercase letters, digits and '-' (e.g. 'anki-sync-server')" >&2
        exit 1
    }

    # Same file and path as the defaults of microvm-services' sopsFile and hostKeySecret.
    file=secrets/host-keys/{{NAME}}.sops.yaml
    # Replacing a host key breaks every secret encrypted for the old one, so never overwrite.
    [[ ! -e "$file" ]] || { echo "error: $file already exists" >&2; exit 1; }

    # Its readers are you and HOST. Named here, since .sops.yaml only gets the rule once the VM is declared;
    # `just secrets-sync` keeps it in line from then on.
    recipients=$(nix eval --raw path:.#inventory --apply 'i: builtins.concatStringsSep "," (builtins.attrValues i.adminAgeKeys ++ [ i.{{HOST}}.age ])')

    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    ssh-keygen -q -t ed25519 -N "" -C '{{NAME}}' -f "$tmp/key"

    mkdir -p secrets/host-keys
    jq -Rs --arg name '{{NAME}}' '{services: {($name): {ssh_host_ed25519: .}}}' < "$tmp/key" \
        | sops --config /dev/null encrypt --age "$recipients" --filename-override "$file" --input-type json --output-type yaml /dev/stdin > "$file"

    echo "public key: $(cat "$tmp/key.pub")"
    echo "age key:    $(ssh-to-age < "$tmp/key.pub")"

# Save server HOST's own ssh host key (its sops identity, pinned in the inventory) into secrets/host-keys/HOST.sops.yaml,
# readable only by you, so `just install` can put it back. Run `just secrets-sync` afterwards.
save-host-key HOST:
    #!/usr/bin/env bash
    set -euo pipefail

    file=secrets/host-keys/{{HOST}}.sops.yaml
    [[ ! -e "$file" ]] || { echo "error: $file already exists" >&2; exit 1; }

    pinned=$(nix eval --raw path:.#inventory.{{HOST}}.sshHostKey)
    recipients=$(nix eval --raw path:.#inventory --apply 'i: builtins.concatStringsSep "," (builtins.attrValues i.adminAgeKeys)')

    umask 077
    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    just remote '{{HOST}}' sudo cat /etc/ssh/ssh_host_ed25519_key > "$tmp/key"
    [[ "$(ssh-keygen -y -f "$tmp/key" | cut -d' ' -f1,2)" == "$pinned" ]] || { echo "error: {{HOST}}'s key is not inventory.{{HOST}}.sshHostKey" >&2; exit 1; }

    # No config: .sops.yaml has no rule for the new file until `just secrets-sync`, and sops would insist on one.
    jq -Rs '{services: {"{{HOST}}": {ssh_host_ed25519: .}}}' < "$tmp/key" \
        | sops --config /dev/null encrypt --age "$recipients" --filename-override "$file" --input-type json --output-type yaml /dev/stdin > "$tmp/out"
    mkdir -p secrets/host-keys
    install -m 644 "$tmp/out" "$file"
    echo "saved $file; now run: just secrets-sync"

# What survives a reboot of HOST, owner and mode included.
persisted HOST:
    @nix eval --raw path:.#nixosConfigurations.{{HOST}}.config.preservation.preserveAt --apply 'at: let p = at."/persist"; in builtins.concatStringsSep "\n" (map (d: "${d.directory} ${d.user}:${d.group} ${d.mode}") p.directories ++ map (f: f.file) p.files) + "\n"'

# ERASE a machine's disk and install server HOST on it, with its ssh host key (docs/impermanence.md). TARGET is an installer
# (root@<ip>), which is left powered on but not rebooted; without TARGET the running HOST itself is reinstalled and rebooted.
# With JUMP=user@host set, everything goes through that ssh server (homebase from away, whose own reinstall cuts the tailnet).
# ARGS go to nixos-anywhere, e.g. `--build-on remote` on a slow connection.
install HOST TARGET='' *ARGS='':
    #!/usr/bin/env bash
    set -euo pipefail

    file=secrets/host-keys/{{HOST}}.sops.yaml
    [[ -e "$file" ]] || { echo "error: no $file: run \`just save-host-key {{HOST}}\` while {{HOST}} still runs" >&2; exit 1; }
    device=$(nix eval --raw path:.#nixosConfigurations.{{HOST}}.config.disko.devices.disk.main.device)
    pinned=$(nix eval --raw path:.#inventory.{{HOST}}.sshHostKey)

    target='{{TARGET}}'
    phases=kexec,disko,install
    if [[ -z "$target" ]]; then
        target=$(nix eval --raw path:.#inventory.{{HOST}} --apply 'm: "${m.sshUser or "admin"}@${m.ip}"')
        phases+=,reboot
    fi
    jump=()
    [[ -z "${JUMP:-}" ]] || jump=(ProxyJump="$JUMP")

    # Extracted over / of the new system: the directories keep their modes, so only the key itself is private.
    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    key="$tmp/root/persist/etc/ssh/ssh_host_ed25519_key"
    mkdir -p -m 755 "$tmp/root" "$tmp/root/persist" "$tmp/root/persist/etc" "$tmp/root/persist/etc/ssh"
    (umask 077; sops decrypt --extract '["services"]["{{HOST}}"]["ssh_host_ed25519"]' "$file" > "$key")
    ssh-keygen -y -f "$key" > "$key.pub"
    chmod 644 "$key.pub"
    [[ "$(cut -d' ' -f1,2 "$key.pub")" == "$pinned" ]] || { echo "error: the key in $file is not inventory.{{HOST}}.sshHostKey" >&2; exit 1; }

    echo "Disks of $target:"
    ssh "${jump[@]/#/-o}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$target" 'hostname; lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS'
    echo
    echo "This ERASES $device on $target, including /persist. Only the ssh host key is put back; restore anything else in"
    echo "\`just persisted {{HOST}}\` yourself."
    read -rp "Type {{HOST}} to continue: " answer
    [[ "$answer" == '{{HOST}}' ]] || { echo "aborted" >&2; exit 1; }

    nixos-anywhere --flake path:.#{{HOST}} --target-host "$target" --extra-files "$tmp/root" --phases "$phases" ${jump:+--ssh-option "${jump[0]}"} {{ARGS}}

    [[ -z '{{TARGET}}' ]] || echo "Installed, not rebooted. Shut the old {{HOST}} down BEFORE starting this one: they share the address, the ssh key and the NVMe-oF volumes."

# Regenerate .sops.yaml from the flake (a file's readers are the machines that use it, lib.sopsConfig) and re-encrypt every
# sops file for its readers. Run it after moving a service to another host or adding one.
secrets-sync:
    #!/usr/bin/env bash
    set -euo pipefail

    nix eval --raw path:.#lib.sopsConfig > .sops.yaml.new
    mv .sops.yaml.new .sops.yaml
    find secrets -name '*.sops.yaml' -print0 | xargs -0 -n1 sops updatekeys --yes

# Create what is missing of the secrets that sandbox NAME (default: all) declares, and list what only you can set.
# Its ssh host key, its NVMe-oF keys and every secret marked `random`; existing values are never touched.
generate-secrets NAME='':
    #!/usr/bin/env bash
    set -euo pipefail

    # entries: each declared secret and where it comes from.
    sandboxes=$(nix eval --no-warn-dirty --json path:.#nixosConfigurations --apply '
      hosts: builtins.concatLists (builtins.attrValues (builtins.mapAttrs (host: system:
        map (s: rec {
          inherit host;
          inherit (s) name runtime;
          inherit (s.secrets) path;
          inherit (s.persist) hostNqn;
          nvmeOf = runtime == "microvm" && s.persist.volume != null;
          entries = builtins.mapAttrs (_: e: if e.random then "random" else "manual") s.secrets.entries
            // (if nvmeOf then { nvmeofKey = "dhchap"; nvmeofCtrlKey = "dhchap"; } else { });
        }) (builtins.filter (s: s.enable) (builtins.attrValues (system.config.sandboxes or { })))
      ) hosts))' | jq -c --arg name '{{NAME}}' '.[] | select($name == "" or .name == $name)')
    [[ -n "$sandboxes" ]] || { echo "error: no enabled sandbox '{{NAME}}'" >&2; exit 1; }

    while IFS= read -r sandbox <&3; do
        IFS=$'\t' read -r name host runtime file nvmeOf hostNqn < <(jq -r '[.name, .host, .runtime, .path, .nvmeOf, .hostNqn // ""] | @tsv' <<< "$sandbox")
        hostKey=secrets/host-keys/$name.sops.yaml

        if [[ "$runtime" == microvm && ! -e "$hostKey" ]]; then
            echo "$name: new ssh host key. Put it into modules/inventory.nix (sshHostKey, age), then run \`just secrets-sync\`:"
            just new-microvm-host-key "$name" "$host"
        fi
        if [[ "$nvmeOf" == true && -z "$hostNqn" ]]; then
            hostNqn=nqn.2014-08.org.nvmexpress:uuid:$(< /proc/sys/kernel/random/uuid)
            echo "$name: set persist.hostNqn = \"$hostNqn\";"
        fi

        # A file that can't be decrypted ends the run here, rather than looking empty.
        have='{}'
        [[ ! -e "$file" ]] || have=$(sops decrypt --output-type json "$file")
        missing=$(jq -r --argjson sandbox "$sandbox" '. as $have | $sandbox.entries | to_entries[]
            | (.key / "/") as $path | select($have | getpath($path) == null)
            | [.value, .key, ($path | map("[\(tojson)]") | add)] | @tsv' <<< "$have")
        [[ -n "$missing" ]] || continue

        while IFS=$'\t' read -r kind key path <&4; do
            case "$kind" in
                random) value=$(openssl rand -hex 32) ;;
                dhchap) value=$(nvme gen-dhchap-key --nqn="$hostNqn") ;;
                manual) echo "$name: $key is yours to set: sops $file"; continue ;;
            esac
            if [[ ! -e "$file" ]]; then
                [[ "$runtime" == microvm ]] || { echo "error: $file does not exist" >&2; exit 1; }
                # Its readers are you and the microVM, by its host key: .sops.yaml may not have the rule yet.
                admins=$(nix eval --no-warn-dirty --raw path:.#inventory.adminAgeKeys --apply 'k: builtins.concatStringsSep "," (builtins.attrValues k)')
                age=$(sops decrypt --extract "[\"services\"][\"$name\"][\"ssh_host_ed25519\"]" "$hostKey" | ssh-keygen -y -f /dev/stdin | ssh-to-age)
                mkdir -p "$(dirname "$file")"
                new=$(sops --config /dev/null encrypt --age "$admins,$age" --filename-override "$file" --input-type json --output-type yaml /dev/stdin <<< '{}')
                printf '%s\n' "$new" > "$file"
            fi
            # Through stdin and the builtin printf: a secret in an argument shows up in /proc/*/cmdline while the command runs.
            printf '%s' "$value" | jq -Rs . | sops set --value-stdin "$file" "$path"
            echo "$name: created $key in $file"
            [[ "$kind" != dhchap ]] || echo "    TrueNAS needs it for this host: sops decrypt --extract '$path' $file"
        done 4<<< "$missing"
    done 3<<< "$sandboxes"

# Print a new NVMe-oF host NQN and DHCHAP keys.
new-nvme-of-key:
    #!/usr/bin/env bash
    set -euo pipefail

    nqn=$(nvme gen-hostnqn)
    echo "hostNqn:       $nqn"
    echo "nvmeofKey:     $(nvme gen-dhchap-key --nqn="$nqn")"
    echo "nvmeofCtrlKey: $(nvme gen-dhchap-key --nqn="$nqn")"

# Write HOST's hardware report (nixos-facter, as root on HOST) to facter/HOST.json, read by hardware.facter.
# Serial numbers are dropped: NixOS doesn't use them, and the report is committed. Run it again after a hardware change.
facter HOSTNAME:
    #!/usr/bin/env bash
    set -euo pipefail

    # The nixpkgs this repo builds with, so the report's version matches its facter module.
    rev=$(nix run nixpkgs#jq -- -r .nodes.nixpkgs.locked.rev flake.lock)
    cmd="sudo nix --extra-experimental-features 'nix-command flakes' run github:NixOS/nixpkgs/$rev#nixos-facter"

    if [[ '{{HOSTNAME}}' == "$(hostname)" ]]; then
        report=$(bash -c "$cmd")
    else
        report=$(just remote '{{HOSTNAME}}' "$cmd")
    fi

    mkdir -p facter
    nix run nixpkgs#jq -- 'walk(if type == "object" then del(.serial) else . end)' <<< "$report" > 'facter/{{HOSTNAME}}.json'
    echo "wrote facter/{{HOSTNAME}}.json"

# List every sandbox's persistent volume (zvol on the NAS): the checklist for TrueNAS snapshot tasks (backup = yes).
sandbox-volumes:
    #!/usr/bin/env bash
    set -euo pipefail

    nix eval --raw --impure --expr '
      let
        flake = builtins.getFlake (toString ./.);
        lib = flake.inputs.nixpkgs.lib;
        row = host: name: s: v: snapshot:
          "${host}\t${name}\t${lib.last (lib.splitString ":" v.nqn)}\t${v.mountPoint}\t${snapshot}\t${if s.enable then "" else "(disabled)"}";
        rows = lib.concatLists (lib.mapAttrsToList (host: c:
          lib.concatLists (lib.mapAttrsToList (name: s:
            lib.optional (s.persist.volume != null) (row host name s s.persist.volume (if s.persist.volume.backup then "yes" else "no"))
          ) (c.config.sandboxes or { }))
        ) flake.nixosConfigurations);
      in lib.concatStringsSep "\n" ([ "HOST\tSANDBOX\tZVOL\tMOUNT\tBACKUP\t" ] ++ rows) + "\n"
    ' | column -t -s $'\t'

# A host's file keeps it under syncthing/{cert,key}; the server VM's own file (secrets/services/syncthing.sops.yaml) at the top level.
# Generate the Syncthing identity of device NAME into FILE (default: secrets/hosts/NAME.sops.yaml) and print its device ID; --rotate replaces one.
new-syncthing-key NAME FILE='' *FLAGS:
    #!/usr/bin/env bash
    set -euo pipefail

    [[ '{{NAME}}' =~ ^[a-z0-9-]+$ ]] || { echo "error: '{{NAME}}' is not a valid device name" >&2; exit 1; }
    file='{{FILE}}'
    file=${file:-secrets/hosts/{{NAME}}.sops.yaml}
    [[ -f "$file" ]] || { echo "error: $file does not exist (create it with sops first, so .sops.yaml decides who can read it)" >&2; exit 1; }

    # Same paths as the sops secrets that services.syncthing.{cert,key} read.
    prefix='["syncthing"]'
    [[ "$file" == secrets/services/syncthing.sops.yaml ]] && prefix=''
    cert="$prefix[\"cert\"]"
    key="$prefix[\"key\"]"

    # The identity is the device ID every peer has configured: replacing it is a rotation, never an accident.
    if sops decrypt --extract "$cert" "$file" >/dev/null 2>&1 && [[ " {{FLAGS}} " != *' --rotate '* ]]; then
        echo "error: $file already has a Syncthing identity; pass --rotate to replace it (changes the device ID)" >&2
        exit 1
    fi

    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    syncthing generate --home "$tmp" >/dev/null 2>&1
    id=$(syncthing device-id --home "$tmp")

    jq -Rs . < "$tmp/cert.pem" | sops set --value-stdin "$file" "$cert"
    jq -Rs . < "$tmp/key.pem" | sops set --value-stdin "$file" "$key"

    echo "device ID: $id"
    echo "set inventory.{{NAME}}.syncthingId = \"$id\"; in modules/inventory.nix, then deploy {{NAME}} and its peers."

# Keys are reusable and valid for a year: one for the trusted machines, tagged ones for the vps (tag:vps),
# the monitoring VM (tag:monitoring) and the mail VM (tag:mail).
# Only machines that (re)join use them, so nobody is disconnected; deploy before the old ones expire (`headscale preauthkeys list`).
# Create new tailnet pre-auth keys in headscale and write them to sops.
new-tailnet-keys:
    #!/usr/bin/env bash
    set -euo pipefail

    host="admin@$(nix eval --no-warn-dirty --raw path:.#inventory.homebase.ip)"
    hs() { ssh "$host" sudo headscale "$@" --output json </dev/null; }
    user=$(hs users list | jq -r '.[] | select(.name == "kristian") | .id')
    key() { hs preauthkeys create --user "$user" --reusable --expiration 8760h "$@" | jq -r .key; }
    # Through stdin and the builtin printf: a secret in an argument shows up in /proc/*/cmdline while the command runs.
    set_secret() { printf '%s' "$3" | jq -Rs . | sops set --value-stdin "$1" "$2"; }

    shared=secrets/shared/tailnet.sops.yaml
    if [ ! -e "$shared" ]; then
        echo '{}' > "$shared"
        sops encrypt --in-place "$shared"
    fi
    set_secret "$shared" '["tailnet"]["authKey"]' "$(key)"
    set_secret secrets/hosts/vps.sops.yaml '["tailnet"]["authKey"]' "$(key --tags tag:vps)"
    set_secret secrets/services/monitoring.sops.yaml '["tailnet"]["authKey"]' "$(key --tags tag:monitoring)"
    set_secret secrets/services/mail.sops.yaml '["tailnet"]["authKey"]' "$(key --tags tag:mail)"

# Generate a new attic JWT secret, mint its tokens and write all of them to sops. Invalidates the old tokens.
new-attic-tokens:
    #!/usr/bin/env bash
    set -euo pipefail

    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT

    # atticadm only parses these sections, it never opens the database or storage.
    printf '[database]\nurl = "sqlite::memory:"\n[storage]\ntype = "local"\npath = "/nonexistent"\n[chunking]\nnar-size-threshold = 65536\nmin-size = 16384\navg-size = 65536\nmax-size = 262144\n' > "$tmp/mint.toml"

    ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=$(openssl genrsa -traditional 4096 | base64 -w0)
    export ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64
    mint() { atticadm -f "$tmp/mint.toml" make-token --validity 10y "$@"; }
    # Through stdin and the builtin printf: a secret in an argument shows up in /proc/*/cmdline while the command runs.
    set_secret() { printf '%s' "$3" | jq -Rs . | sops set --value-stdin "$1" "$2"; }

    set_secret secrets/services/attic.sops.yaml '["atticd"]["environment"]' "ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=\"$ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64\""
    set_secret secrets/services/attic.sops.yaml '["attic"]["bootstrap-token"]' "$(mint --sub attic-bootstrap --pull main --create-cache main)"
    set_secret secrets/shared/nix-cache.sops.yaml '["attic"]["push-token"]' "$(mint --sub attic-watch-store --pull main --push main)"

# The phone's password is printed once, for the ntfy app; Alertmanager publishes with a token. Replaces the old ones on the next deploy.
# Create the ntfy users of the monitoring VM (the phone's and Alertmanager's) and write them to sops.
new-ntfy-users:
    #!/usr/bin/env bash
    set -euo pipefail

    ntfy() { nix run --no-warn-dirty path:.#nixosConfigurations.hypervisor.pkgs.ntfy-sh -- "$@" 2>/dev/null; }
    # ntfy wants a bcrypt hash per user; it asks for the password twice.
    hash() { printf '%s\n%s\n' "$1" "$1" | ntfy user hash; }
    # Through stdin and the builtin printf: a secret in an argument shows up in /proc/*/cmdline while the command runs.
    set_secret() { printf '%s' "$3" | jq -Rs . | sops set --value-stdin "$1" "$2"; }

    file=secrets/services/monitoring.sops.yaml
    vps=secrets/hosts/vps.sops.yaml
    phone=$(openssl rand -base64 24)
    set_secret "$file" '["ntfy"]["phonePasswordHash"]' "$(hash "$phone")"
    set_secret "$vps" '["ntfy"]["phonePasswordHash"]' "$(hash "$phone")"
    # Alertmanager signs in with its token only; the password behind this hash is never used, so it isn't kept.
    set_secret "$file" '["ntfy"]["alertmanagerPasswordHash"]' "$(hash "$(openssl rand -base64 24)")"
    set_secret "$file" '["ntfy"]["alertmanagerToken"]' "$(ntfy token generate)"

    # The vps' own ntfy, for the dead man's switch.
    set_secret "$vps" '["ntfy"]["publisherPasswordHash"]' "$(hash "$(openssl rand -base64 24)")"
    set_secret "$vps" '["ntfy"]["publisherToken"]' "$(ntfy token generate)"

    echo "ntfy app: servers https://home.ntfy.krsnik.at and https://offsite.ntfy.krsnik.at, user phone, password $phone, topic alerts"

# Generate a new attic cache signing key into sops and print the public half for cachePublicKey in nix-cache.nix.
new-attic-cache-key:
    #!/usr/bin/env bash
    set -euo pipefail

    key=$(nix key generate-secret --key-name nix-cache.krsnik.at-1)
    printf '%s' "$key" | jq -Rs . | sops set --value-stdin secrets/services/attic.sops.yaml '["attic"]["cache-key"]'
    echo "cachePublicKey: $(nix key convert-secret-to-public <<< "$key")"

# Build every nixosConfiguration (substituted from the cache where possible). attic-watch-store pushes the new paths.
build-all *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail

    hosts=$(nix eval --raw path:.#nixosConfigurations --apply 'x: builtins.concatStringsSep " " (builtins.attrNames x)')
    nix build --no-link --keep-going {{ARGS}} $(for host in $hosts; do echo "path:.#nixosConfigurations.$host.config.system.build.toplevel"; done)

# Build every nixosConfiguration and push the whole closures, also paths attic-watch-store skipped as not new.
push-all *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail

    # A plain assignment, so set -e stops here if sops fails.
    token=$(sops decrypt --extract '["attic"]["push-token"]' secrets/shared/nix-cache.sops.yaml)

    # Logged in only for this run, and only attic gets the temporary config dir (sops needs the real one for its key).
    # printf is a builtin, so the token never shows up in a process' arguments.
    config=$(mktemp -d)
    trap 'rm -r "$config"' EXIT
    mkdir "$config/attic"
    printf 'default-server = "local"\n[servers.local]\nendpoint = "https://nix-cache.krsnik.at"\ntoken = "%s"\n' "$token" > "$config/attic/config.toml"

    just build-all --print-out-paths {{ARGS}} | XDG_CONFIG_HOME="$config" attic push main --stdin --ignore-upstream-cache-filter

# Run dns-sync locally with homebase's config and Cloudflare token: plan (default), validate, dump <zone> <dir>; apply writes.
dns *ARGS='plan':
    #!/usr/bin/env bash
    set -euo pipefail

    CLOUDFLARE_TOKEN=$(sops decrypt --extract '["cloudflare-api-key"]' secrets/hosts/homebase.sops.yaml)
    export CLOUDFLARE_TOKEN
    nix run 'path:.#nixosConfigurations.homebase.config.dns.sync.package' -- {{ARGS}}

# Generate TLS key N (default: the next free one) of mailserver HOST into secrets/hosts/HOST.sops.yaml and write its CSR and TLSA record data (DANE).
new-mail-tls-key HOST N='':
    #!/usr/bin/env bash
    set -euo pipefail

    config='path:.#nixosConfigurations.{{HOST}}.config'
    fqdn=$(nix eval --raw "$config.mailserver-dane.fqdn")
    tlsKey=$(nix eval "$config.mailserver-dane.tlsKey")
    # Same file, secret and CSR path as nixosModules.mailserver-dane (modules/system/modules/mailserver-dane).
    file=secrets/hosts/{{HOST}}.sops.yaml
    dir=$(nix eval --raw "$config.mailserver-dane.csrDir")

    # Numbers only go up: above tlsKey and every key that exists, in the repo or still in sops.
    used=$( { ls "$dir" 2>/dev/null | sed -n 's/^key-\([0-9]*\)\..*/\1/p'
              sops decrypt --extract '["mailserver"]' "$file" 2>/dev/null | jq -r 'keys[]' | sed -n 's/^tls-key-//p'
              echo $((tlsKey - 1)); } | sort -n | tail -1 )
    next=$((used + 1))
    n='{{N}}'
    n=${n:-$next}

    [[ "$n" =~ ^[0-9]+$ ]] || { echo "error: '$n' is not a key number (next free: $next)" >&2; exit 1; }
    # A TLSA record may pin an existing key, and a key below tlsKey was retired: never reuse either.
    if (( n < next )); then
        echo "error: key $n of {{HOST}} exists or is below tlsKey $tlsKey (next free: $next)" >&2
        exit 1
    fi

    path="[\"mailserver\"][\"tls-key-$n\"]"
    csr=$dir/key-$n.csr

    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$tmp/key.pem"
    openssl req -new -key "$tmp/key.pem" -subj "/CN=$fqdn" -addext "subjectAltName=DNS:$fqdn" -out "$tmp/key.csr"

    jq -Rs . < "$tmp/key.pem" | sops set --value-stdin "$file" "$path"
    mkdir -p "$(dirname "$csr")"
    mv "$tmp/key.csr" "$csr"

    # Published by dns-sync once homebase is deployed (every key from tlsKey on, see mailserver-dane.nix).
    source modules/system/modules/mailserver-dane/dane.sh
    pubkey_of_key < "$tmp/key.pem" | tlsa_of_pubkey > "${csr%.csr}.tlsa"
    echo "_25._tcp.$fqdn. TLSA $(< "${csr%.csr}.tlsa")"

# Write the CSRs of mailserver HOST's existing TLS keys anew, for the MX name it has now. The keys and their TLSA records stay the same.
mail-tls-csrs HOST:
    #!/usr/bin/env bash
    set -euo pipefail

    config='path:.#nixosConfigurations.{{HOST}}.config'
    fqdn=$(nix eval --no-warn-dirty --raw "$config.mailserver-dane.fqdn")
    dir=$(nix eval --no-warn-dirty --raw "$config.mailserver-dane.csrDir")

    source modules/system/modules/mailserver-dane/dane.sh
    tmp=$(mktemp -d)
    trap 'rm -r "$tmp"' EXIT
    for tlsa in "$dir"/key-*.tlsa; do
        name=$(basename "$tlsa" .tlsa)
        sops decrypt --extract "[\"mailserver\"][\"tls-$name\"]" secrets/hosts/{{HOST}}.sops.yaml > "$tmp/key.pem"
        [[ "$(pubkey_of_key < "$tmp/key.pem" | tlsa_of_pubkey)" == "$(< "$tlsa")" ]] || { echo "error: $name in sops isn't the key in $tlsa" >&2; exit 1; }
        openssl req -new -key "$tmp/key.pem" -subj "/CN=$fqdn" -addext "subjectAltName=DNS:$fqdn" -out "$tmp/key.csr"
        mv "$tmp/key.csr" "$dir/$name.csr"
        echo "$dir/$name.csr: $fqdn"
    done

# Pin IMAGE ("name:tag", default: every image in docker-images.json) to the current digest of its tag.
pin-image IMAGE='':
    #!/usr/bin/env bash
    set -euo pipefail

    images='{{IMAGE}}'
    for image in ${images:-$(jq -r 'keys[]' docker-images.json)}; do
        [[ "$image" =~ :[^:/]+$ ]] || { echo "error: '$image' has no tag" >&2; exit 1; }
        pin=$(nix-prefetch-docker --json --quiet --image-name "${image%:*}" --image-tag "${image##*:}" </dev/null)
        jq -S --arg i "$image" --argjson pin "$pin" '.[$i] = {digest: $pin.imageDigest, hash: $pin.hash}' docker-images.json > docker-images.json.new
        mv docker-images.json.new docker-images.json
        echo "$image"
    done

# Fail if the tag of any image in docker-images.json has moved away from its pinned digest.
check-images:
    #!/usr/bin/env bash
    set -euo pipefail

    status=0
    for image in $(jq -r 'keys[]' docker-images.json); do
        pinned=$(jq -r --arg i "$image" '.[$i].digest' docker-images.json)
        current=sha256:$(skopeo inspect --raw "docker://$image" </dev/null | sha256sum | cut -d' ' -f1)
        if [[ "$current" != "$pinned" ]]; then
            echo "$image moved: $pinned -> $current (run: just pin-image $image)"
            status=1
        fi
    done
    exit "$status"
