default:
  @just --list

get-age-key HOST:
    ssh admin@{{HOST}} cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age
