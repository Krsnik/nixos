# My Systems Flake

## Foreword

This flake contains the system configuration of the entire network.

The documents in `docs/` are drafted in accordance with the rules given in the ISO/IEC Directives, Part 2.

The following verbal forms are used:

- "shall" indicates a requirement;
- "should" indicates a recommendation;
- "may" indicates a permission;
- "can" indicates a possibility or a capability.

Dates and times are given in accordance with ISO 8601.

## Introduction

### Topology

![Overview of the system topology](docs/topology/main.svg)

![Overview of the network topology](docs/topology/network.svg)

### Formatting

All repository code shall be formatted after each change, as specified in [Formatting](docs/formatting.md).
`nix flake check` treats a formatting mistake as an error.

NOTE The git object format of this repository breaks bare `nix fmt`, `nix build .#<attribute>` and `nix develop`.
See [Git SHA-256](docs/sha-256.md).

## Documents

- [Setup](docs/setup.md)
- [Workstation](docs/workstation.md)
- [Formatting](docs/formatting.md)
- [Git SHA-256](docs/sha-256.md)
- [Secrets](docs/secrets.md)
- [GPG](docs/gpg.md)
- [Secure Boot](docs/secure-boot.md)
- [Fingerprint](docs/fingerprint.md)
- [Micro VMs](docs/microvms.md)
- [NVMe over Fabrics](docs/nvme-of.md)
- [VPN](docs/vpn.md)
- [Mailserver](docs/mailserver.md)
- [Services](docs/services/README.md)
  - [Jellyfin](docs/services/jellyfin.md)
  - [Keycloak](docs/services/keycloak.md)
  - [Logseq](docs/services/logseq.md)
  - [Passbolt](docs/services/passbolt.md)
- [Troubleshooting](docs/troubleshooting.md)
