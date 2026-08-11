alias fmt := format

default:
  @just --list

format:
    nix fmt

remote HOSTNAME='' *COMMAND='':
    #!/usr/bin/env bash
    set -euo pipefail

    # Format: "node:port" or "node:port:nohostkey" to disable host key checking
    declare -A overrides=(
      [anki-sync-server]="hypervisor:22000:nohostkey"
    )

    get_flake_nodes() {
      nix eval --no-warn-dirty --raw .#deploy.nodes --apply 'x: builtins.concatStringsSep " " (builtins.attrNames x)'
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
      for node in $flake_nodes; do [[ "$node" == "$hostname" ]] && return 0; done
      [[ -v overrides["$hostname"] ]] && return 0
      return 1
    }

    print_help() {
      echo "Available hosts:"
      local flake_nodes
      flake_nodes=$(get_flake_nodes)
      for node in $flake_nodes; do echo "  $node"; done
      for key in "${!overrides[@]}"; do echo "  $key  (via ${overrides[$key]})"; done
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

    if [[ -v overrides['{{HOSTNAME}}'] ]]; then
      via_node="${overrides['{{HOSTNAME}}']%%:*}"
      remainder="${overrides['{{HOSTNAME}}']#*:}"
      port="${remainder%%:*}"
      flags="${remainder#*:}"
      host=$(nix eval --no-warn-dirty --raw .#deploy.nodes."$via_node".hostname)
    else
      host=$(nix eval --no-warn-dirty --raw .#deploy.nodes.'{{HOSTNAME}}'.hostname)
      port=22
      flags=""
    fi

    ssh_opts=()
    if [[ "$flags" == *nohostkey* ]]; then
      ssh_opts+=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
    fi

    ssh "${ssh_opts[@]}" -p "$port" admin@"$host" {{COMMAND}}

get-age-key HOSTNAME='': (remote HOSTNAME "cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age")
