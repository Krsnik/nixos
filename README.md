# My Systems Flake

This flake contains the system configuration of my entire network.

## Topology

![Overview of the system topology](docs/topology/main.svg)

![Overview of the network topology](docs/topology/network.svg)

## Notes

- After each change execute `nix fmt` to automatically format all repository code.
  Code formatting mistakes are treated as errors by `nix flake check`.

## Documentation

- [Setup](docs/setup.md)
- [Secrets](docs/secrets.md)
- [GPG](docs/gpg.md)
- [Micro VMs](docs/microvms.md)
- [VPN](docs/vpn.md)
- [Workstation](docs/workstation.md)
- [Webserver](docs/mailserver.md)
- [Fingerprint](docs/fingerprint.md)
- [Services](docs/services/README.md)
  - [Jellyfin](docs/services/jellyfin.md)
  - [Passbolt](docs/services/passbolt.md)
- [Troubleshooting](docs/troubleshooting.md)
