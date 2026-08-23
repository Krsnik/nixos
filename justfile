alias fmt := format

default:
  @just --list

format: generate-topology
    nix fmt

generate-topology:
    #!/usr/bin/env bash
    set -euo pipefail

    nix build .#topology.x86_64-linux.config.output
    rm -rf ./docs/topology
    mkdir -p ./docs/topology
    cp -r -a ./result/* ./docs/topology

remote HOSTNAME='' *COMMAND='':
    #!/usr/bin/env bash
    set -euo pipefail

    get_flake_nodes() {
      nix eval --no-warn-dirty --raw .#inventory --apply 'x: builtins.concatStringsSep " " (builtins.attrNames x)'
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

    host=$(nix eval --no-warn-dirty --raw .#inventory.'{{HOSTNAME}}'.ip)
    port=22
    ssh_opts=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

    ssh "${ssh_opts[@]}" -p "$port" admin@"$host" {{COMMAND}}

get-age-key HOSTNAME='': (remote HOSTNAME "cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age")
