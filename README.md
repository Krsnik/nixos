# My Systems Flake

This flake contains the system configuration of my entire network.

## Topology

![Overview of the system topology](docs/topology/main.svg)

![Overview of the network topology](docs/topology/network.svg)

## Notes

- After each change format all repository code (see [Formatting](docs/formatting.md)).
  Code formatting mistakes are treated as errors by `nix flake check`.
  > **Note:** this repo's git object format currently breaks bare `nix fmt`/`nix build .#x`/`nix develop` with
  > `unknown object format 'sha256'`. See [SHA-256](docs/sha-256.md) for the workaround
  > (`nix fmt` needs a different fix than the rest, since it doesn't take a flakeref argument).

## Documentation

- [Setup](docs/setup.md)
- [Secrets](docs/secrets.md)
- [GPG](docs/gpg.md)
- [Micro VMs](docs/microvms.md)
- [VPN](docs/vpn.md)
- [Workstation](docs/workstation.md)
- [Mailserver](docs/mailserver.md)
- [DNS](docs/dns.md)
- [Secure Boot](docs/secure-boot.md)
- [NVMe over Fabrics](docs/nvme-of.md)
- [Formatting](docs/formatting.md)
- [Fingerprint](docs/fingerprint.md)
- [SHA-256](docs/sha-256.md)
- [Services](docs/services/README.md)
  - [Jellyfin](docs/services/jellyfin.md)
  - [Keycloak](docs/services/keycloak.md)
  - [Logseq](docs/services/logseq.md)
  - [Passbolt](docs/services/passbolt.md)
- [Troubleshooting](docs/troubleshooting.md)
