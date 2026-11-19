alias fmt := format

default:
  @just --list

format: generate-topology
    nix fmt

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

    get_flake_nodes() {
        nix eval --no-warn-dirty --raw path:.#inventory --apply 'x: builtins.concatStringsSep " " (builtins.attrNames x)'
    }

    get_all_hosts() {
        local flake_nodes
        flake_nodes=$(get_flake_nodes)
        for node in $flake_nodes; do echo "$node"; done
        for key in "${!overrides[@]}"; do echo "$key"; done
    }

    is_valid() {
        local hostname="$1"
        local flake_nodes
        flake_nodes=$(get_flake_nodes)
        for node in $flake_nodes; do
        [[ "$node" == "$hostname" ]] && return 0;
        done
        return 1
    }

    print_help() {
        echo "Available hosts:"
        local flake_nodes
        flake_nodes=$(get_flake_nodes)
        for node in $flake_nodes; do
        echo "  $node";
        done
    }

    if [[ -z '{{HOSTNAME}}' ]]; then
        print_help
        exit 0
    fi

    if ! is_valid '{{HOSTNAME}}'; then
        echo "error: unknown host '{{HOSTNAME}}'" >&2
        echo "" >&2
        print_help >&2
        exit 1
    fi

    host=$(nix eval --no-warn-dirty --raw path:.#inventory.'{{HOSTNAME}}'.ip)
    port=22

    ssh -p "$port" admin@"$host" {{COMMAND}}

get-age-key HOSTNAME='': (remote HOSTNAME "cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age")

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
