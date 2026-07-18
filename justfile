default:
  @just --list

generate-topology:
    nix build .#topology.x86_64-linux.config.output --log-format internal-json -v |& nom --json
    mkdir -p doc/topology/
    rm -f doc/topology/*
    cp result/* doc/topology/

deploy CONFIGURATION: generate-topology
    deploy .#{{CONFIGURATION}} --skip-checks -- --log-format internal-json -v |& nom --json

get-age-key HOST:
    ssh admin@{{HOST}} cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age
