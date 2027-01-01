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
  > (for formatting, use `just fmt` instead of `nix fmt`).

## Documentation

- [Setup](docs/setup.md)
- [Upgrading NixOS releases](docs/upgrading.md)
- [Secrets](docs/secrets.md)
- [GPG](docs/gpg.md)
- [Micro VMs](docs/microvms.md)
- [Gateway](docs/gateway.md)
- [VPN](docs/vpn.md)
- [VPN Gateway](docs/vpn-gateway.md)
- [Workstation](docs/workstation.md)
- [Mailserver](docs/mailserver.md)
- [DNS](docs/dns.md)
- [Secure Boot](docs/secure-boot.md)
- [NVMe over Fabrics](docs/nvme-of.md)
- [Formatting](docs/formatting.md)
- [Fingerprint](docs/fingerprint.md)
- [SHA-256](docs/sha-256.md)
- [Services](docs/services/README.md)
  - [AT Protocol](docs/services/atproto.md)
  - [Jellyfin](docs/services/jellyfin.md)
  - [Keycloak](docs/services/keycloak.md)
  - [Logseq](docs/services/logseq.md)
  - [Media](docs/services/media.md)
  - [Passbolt](docs/services/passbolt.md)
- [Troubleshooting](docs/troubleshooting.md)
